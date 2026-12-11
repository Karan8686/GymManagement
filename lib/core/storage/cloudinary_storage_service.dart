import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../utils/logger.dart';
import '../config/app_config_service.dart';
import '../config/env.dart';
import '../supabase/supabase_client_provider.dart';

/// Shared long-lived [http.Client] for Cloudinary uploads so refreshing
/// [appConfigProvider] does not close an in-flight client.
final cloudinaryHttpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

/// Riverpod provider for [CloudinaryStorageService].
final cloudinaryStorageServiceProvider = Provider<CloudinaryStorageService>(
  (ref) {
    final client = ref.watch(cloudinaryHttpClientProvider);
    final supabase = ref.watch(supabaseClientProvider);
    final config = ref.watch(appConfigProvider).valueOrNull;
    return CloudinaryStorageService(
      client,
      null,
      supabase,
      config?.cloudinaryCloudName,
      config?.cloudinaryUploadPreset,
    );
  },
);

/// Service for unsigned image uploads to Cloudinary and authenticated deletion
/// via the `cloudinary-media` Supabase Edge Function.
class CloudinaryStorageService {
  final http.Client _client;
  final bool _ownsClient;
  final Future<bool> Function(String imageUrl)? _onDeleteViaEdge;
  final SupabaseClient? _supabaseClient;
  final String _cloudName;
  final String _uploadPreset;

  CloudinaryStorageService([
    http.Client? client,
    Future<bool> Function(String imageUrl)? onDeleteViaEdge,
    SupabaseClient? supabaseClient,
    String? cloudName,
    String? uploadPreset,
  ])  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        _onDeleteViaEdge = onDeleteViaEdge,
        _supabaseClient = supabaseClient,
        _cloudName = (cloudName != null && cloudName.trim().isNotEmpty)
            ? cloudName.trim()
            : Env.cloudinaryCloudName,
        _uploadPreset =
            (uploadPreset != null && uploadPreset.trim().isNotEmpty)
                ? uploadPreset.trim()
                : Env.cloudinaryUploadPreset;

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }

  /// Generates a cryptographically random UUIDv4 for client-side member IDs.
  static String generateMemberId() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
    bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant 10
    String hex(int start, int end) => bytes
        .sublist(start, end)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
  }

  static const int _maxUploadDimension = 800;
  static const int _jpegQuality = 75;
  static int _tempFileCounter = 0;

  /// Returns a Cloudinary delivery URL with `f_auto,q_auto` and optional
  /// resizing/face-crop transformations inserted after `/image/upload/`.
  /// Non-Cloudinary URLs are returned unchanged.
  static String optimizedUrl(
    String url, {
    int? width,
    int? height,
    bool cropFace = false,
  }) {
    if (!url.contains('res.cloudinary.com') ||
        !url.contains('/image/upload/')) {
      return url;
    }

    const marker = '/image/upload/';
    final idx = url.indexOf(marker);
    if (idx == -1) return url;

    final prefix = url.substring(0, idx + marker.length);
    final rest = url.substring(idx + marker.length);
    if (rest.startsWith('f_auto') || rest.startsWith('q_auto')) {
      return url;
    }

    final transforms = <String>['f_auto', 'q_auto'];
    if (width != null) transforms.add('w_$width');
    if (height != null) transforms.add('h_$height');
    if (cropFace && width != null && height != null) {
      transforms.addAll(['c_fill', 'g_face']);
    } else if (width != null || height != null) {
      transforms.add('c_limit');
    }

    return '$prefix${transforms.join(',')}/$rest';
  }

  /// Compresses and resizes [imageFile] in a background isolate so uploads
  /// stay small and fast. Returns a temporary compressed [File], or `null` if
  /// the image cannot be decoded (caller falls back to [imageFile]).
  static Future<File?> _compressToTempFile(File imageFile) async {
    try {
      final bytes = await imageFile.readAsBytes();
      final compressedBytes = await compute(_compressImageBytes, bytes);
      if (compressedBytes == null) return null;

      final tempId = _tempFileCounter++;
      final tempFile = File(
        '${Directory.systemTemp.path}/upload_${DateTime.now().microsecondsSinceEpoch}_$tempId.jpg',
      );
      await tempFile.writeAsBytes(compressedBytes, flush: true);
      return tempFile;
    } catch (e, st) {
      Logger.w('CloudinaryStorage', 'Image compression skipped: $e\n$st');
      return null;
    }
  }

  static Uint8List? _compressImageBytes(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;

    final oriented = img.bakeOrientation(decoded);
    final img.Image resized;
    if (oriented.width > _maxUploadDimension ||
        oriented.height > _maxUploadDimension) {
      resized = oriented.width >= oriented.height
          ? img.copyResize(
              oriented,
              width: _maxUploadDimension,
              interpolation: img.Interpolation.linear,
            )
          : img.copyResize(
              oriented,
              height: _maxUploadDimension,
              interpolation: img.Interpolation.linear,
            );
    } else {
      resized = oriented;
    }

    return Uint8List.fromList(img.encodeJpg(resized, quality: _jpegQuality));
  }

  Future<Map<String, dynamic>?> _requestSignedUploadParams(
    String memberId,
  ) async {
    try {
      final supabase = _supabaseClient ?? Supabase.instance.client;
      final response = await supabase.functions
          .invoke(
            'cloudinary-media',
            body: {
              'action': 'sign_upload',
              'member_id': memberId,
            },
          )
          .timeout(const Duration(seconds: 10));

      if (response.status >= 200 &&
          response.status < 300 &&
          response.data is Map) {
        final data = Map<String, dynamic>.from(response.data as Map);
        final apiKey = data['api_key']?.toString().trim() ?? '';
        final timestamp = data['timestamp']?.toString().trim() ?? '';
        final signature = data['signature']?.toString().trim() ?? '';
        if (apiKey.isNotEmpty &&
            timestamp.isNotEmpty &&
            signature.isNotEmpty) {
          return data;
        }
        Logger.w(
          'CloudinaryStorage',
          'Signed upload response missing required fields (api_key/timestamp/signature)',
        );
      }
    } catch (e) {
      Logger.w(
        'CloudinaryStorage',
        'Signed upload params unavailable; falling back to unsigned preset if configured',
        e,
      );
    }
    return null;
  }

  /// Uploads [imageFile] for [memberId], preferring a signed upload via the
  /// `cloudinary-media` Edge Function (deterministic `public_id` + overwrite)
  /// and falling back to the unsigned preset if configured.
  Future<String?> uploadMemberImage(File imageFile, String memberId) async {
    File? compressedFile;
    try {
      final signed = await _requestSignedUploadParams(memberId);
      final effectiveCloudName =
          signed?['cloud_name']?.toString().trim().isNotEmpty == true
              ? signed!['cloud_name'].toString().trim()
              : _cloudName;

      if (effectiveCloudName.isEmpty ||
          (signed == null && _uploadPreset.isEmpty)) {
        Logger.e(
          'CloudinaryStorage',
          'Cloudinary cloud name or upload preset is not configured',
          null,
        );
        return null;
      }

      compressedFile = await _compressToTempFile(imageFile);
      final fileToUpload = compressedFile ?? imageFile;

      final uri = Uri.parse(
        'https://api.cloudinary.com/v1_1/$effectiveCloudName/image/upload',
      );
      final request = http.MultipartRequest('POST', uri);

      if (signed != null) {
        request.fields['api_key'] = signed['api_key'].toString();
        request.fields['timestamp'] = signed['timestamp'].toString();
        request.fields['signature'] = signed['signature'].toString();
        request.fields['folder'] =
            signed['folder']?.toString() ?? 'lions_gym/members';
        request.fields['public_id'] =
            signed['public_id']?.toString() ?? memberId;
        request.fields['overwrite'] =
            (signed['overwrite'] ?? true).toString();
        if (signed['invalidate'] != null) {
          request.fields['invalidate'] = signed['invalidate'].toString();
        }
      } else {
        request.fields['upload_preset'] = _uploadPreset;
        request.fields['folder'] = 'lions_gym/members';
        request.fields['public_id'] =
            '${memberId}_${DateTime.now().millisecondsSinceEpoch}';
      }

      request.files.add(
        await http.MultipartFile.fromPath('file', fileToUpload.path),
      );

      final streamedResponse =
          await _client.send(request).timeout(const Duration(seconds: 30));
      final responseBody = await streamedResponse.stream
          .bytesToString()
          .timeout(const Duration(seconds: 30));

      if (streamedResponse.statusCode == 200) {
        final decoded = jsonDecode(responseBody) as Map<String, dynamic>;
        final secureUrl = decoded['secure_url']?.toString();
        if (secureUrl != null && secureUrl.isNotEmpty) {
          Logger.i('CloudinaryStorage', 'Uploaded member image: $secureUrl');
          return secureUrl;
        }
        Logger.e(
          'CloudinaryStorage',
          'Upload succeeded but secure_url missing',
          responseBody,
        );
        return null;
      }

      Logger.e(
        'CloudinaryStorage',
        'Upload failed with status ${streamedResponse.statusCode}',
        responseBody,
      );
      return null;
    } catch (e, st) {
      Logger.e('CloudinaryStorage', 'Error uploading image to Cloudinary', e, st);
      return null;
    } finally {
      if (compressedFile != null) {
        try {
          if (await compressedFile.exists()) {
            await compressedFile.delete();
          }
        } catch (e) {
          Logger.w('CloudinaryStorage', 'Failed to delete temp image file', e);
        }
      }
    }
  }

  static bool _isCloudinaryUrl(String imageUrl) {
    final uri = Uri.tryParse(imageUrl.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return false;
    final host = uri.host.toLowerCase();
    return host == 'cloudinary.com' || host.endsWith('.cloudinary.com');
  }

  static final RegExp _versionSegmentPattern = RegExp(r'(?:^|/)v\d+/(.+)$');
  static final RegExp _transformSegmentPattern = RegExp(
    r'^(?:[^/]*,[^/]*|(?:f|q|w|h|c|g|e|t|ar|dpr|fl|bo|b|co|d|dl|dn|du|eo|fps|ki|l|o|pg|r|so|u|vc|vs|x|y|z)_[^/]+)$',
  );

  /// Extracts the Cloudinary `public_id` (including folder) from [imageUrl],
  /// matching the `cloudinary-media` Edge Function's extraction logic.
  /// Returns `null` if [imageUrl] is not a valid Cloudinary upload URL.
  static String? extractPublicId(String imageUrl) {
    if (!_isCloudinaryUrl(imageUrl)) return null;
    final uri = Uri.tryParse(imageUrl.trim());
    if (uri == null) return null;

    const marker = '/image/upload/';
    final idx = uri.path.indexOf(marker);
    if (idx == -1) return null;

    var rest = uri.path.substring(idx + marker.length);
    final versionMatch = _versionSegmentPattern.firstMatch(rest);
    if (versionMatch != null) {
      rest = versionMatch.group(1)!;
    } else {
      while (rest.contains('/')) {
        final slashIdx = rest.indexOf('/');
        final segment = rest.substring(0, slashIdx);
        if (!_transformSegmentPattern.hasMatch(segment)) break;
        rest = rest.substring(slashIdx + 1);
      }
    }
    final dotIdx = rest.lastIndexOf('.');
    if (dotIdx != -1) {
      rest = rest.substring(0, dotIdx);
    }
    if (rest.isEmpty) return null;
    return Uri.decodeComponent(rest);
  }

  /// Returns `true` when [oldImageUrl] is a Cloudinary asset that should be
  /// deleted after saving [newImageUrl] (either removed or replaced with a
  /// different `public_id`, avoiding deletion when `overwrite: true` reused
  /// the same `public_id`).
  static bool shouldDeleteReplacedImage(
    String? oldImageUrl,
    String? newImageUrl,
  ) {
    if (oldImageUrl == null || !_isCloudinaryUrl(oldImageUrl)) return false;
    if (newImageUrl == null || newImageUrl.trim().isEmpty) return true;
    final oldPublicId = extractPublicId(oldImageUrl);
    final newPublicId = extractPublicId(newImageUrl);
    if (oldPublicId == null) return false;
    return oldPublicId != newPublicId;
  }

  /// Returns `true` when [uploadedUrl] should be rolled back on save failure,
  /// skipping deletion if it overwrote [oldImageUrl]'s existing `public_id`.
  static bool shouldRollbackUploadedImage(
    String? uploadedUrl,
    String? oldImageUrl,
  ) {
    if (uploadedUrl == null || !_isCloudinaryUrl(uploadedUrl)) return false;
    if (oldImageUrl == null || oldImageUrl.trim().isEmpty) return true;
    final uploadedPublicId = extractPublicId(uploadedUrl);
    final oldPublicId = extractPublicId(oldImageUrl);
    return uploadedPublicId == null || uploadedPublicId != oldPublicId;
  }

  /// Deletes a Cloudinary image by [imageUrl] via the `cloudinary-media`
  /// Supabase Edge Function. Skips non-Cloudinary URLs.
  Future<bool> deleteImageByUrl(String imageUrl) async {
    if (!_isCloudinaryUrl(imageUrl)) {
      return false;
    }

    try {
      if (_onDeleteViaEdge != null) {
        return await _onDeleteViaEdge(imageUrl)
            .timeout(const Duration(seconds: 15));
      }

      final supabase = _supabaseClient ?? Supabase.instance.client;
      final response = await supabase.functions
          .invoke(
            'cloudinary-media',
            body: {
              'action': 'delete',
              'image_url': imageUrl,
            },
          )
          .timeout(const Duration(seconds: 15));

      if (response.status >= 200 && response.status < 300) {
        Logger.i('CloudinaryStorage', 'Deleted Cloudinary image: $imageUrl');
        return true;
      }

      Logger.e(
        'CloudinaryStorage',
        'Delete failed with status ${response.status}',
        response.data,
      );
      return false;
    } catch (e, st) {
      Logger.e('CloudinaryStorage', 'Error deleting image from Cloudinary', e, st);
      return false;
    }
  }
}
