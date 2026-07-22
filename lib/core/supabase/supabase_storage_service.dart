import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../utils/logger.dart';

class SupabaseStorageService {
  final SupabaseClient _client;
  static const String _bucketName = 'member-images';

  SupabaseStorageService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  /// Uploads a image file to Supabase Storage bucket and returns the public CDN URL.
  Future<String?> uploadMemberImage(File imageFile, String memberId) async {
    try {
      final fileExt = imageFile.path.split('.').last.toLowerCase();
      final fileName = '${memberId}_${DateTime.now().millisecondsSinceEpoch}.$fileExt';
      final path = 'avatars/$fileName';

      Logger.d('SupabaseStorage', 'Uploading image to bucket $_bucketName at path $path');

      await _client.storage.from(_bucketName).upload(
            path,
            imageFile,
            fileOptions: const FileOptions(cacheControl: '3600', upsert: true),
          );

      final publicUrl = _client.storage.from(_bucketName).getPublicUrl(path);
      Logger.i('SupabaseStorage', '✅ Image uploaded successfully: $publicUrl');
      return publicUrl;
    } catch (e) {
      Logger.e('SupabaseStorage', 'Error uploading image to Supabase storage', e);
      return null;
    }
  }

  /// Deletes a file from Supabase storage using its public URL or path.
  Future<bool> deleteImageByUrl(String publicUrl) async {
    try {
      final uri = Uri.parse(publicUrl);
      final pathSegments = uri.pathSegments;
      final bucketIndex = pathSegments.indexOf(_bucketName);

      if (bucketIndex != -1 && bucketIndex + 1 < pathSegments.length) {
        final filePath = pathSegments.sublist(bucketIndex + 1).join('/');
        await _client.storage.from(_bucketName).remove([filePath]);
        Logger.i('SupabaseStorage', 'Deleted storage file at $filePath');
        return true;
      }
      return false;
    } catch (e) {
      Logger.e('SupabaseStorage', 'Error deleting image from Supabase storage', e);
      return false;
    }
  }
}
