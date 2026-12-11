import 'dart:convert';
import 'dart:io';

import 'package:classes/core/storage/cloudinary_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeFunctionsClient extends Fake implements FunctionsClient {
  FunctionResponse? nextResponse;
  Object? nextError;
  final List<Map<String, dynamic>> invokedBodies = [];

  @override
  Future<FunctionResponse> invoke(
    String functionName, {
    Map<String, String>? headers,
    Object? body,
    Iterable<MultipartFile>? files,
    Map<String, dynamic>? queryParameters,
    HttpMethod method = HttpMethod.post,
    String? region,
  }) async {
    invokedBodies.add(Map<String, dynamic>.from(body as Map));
    if (nextError != null) throw nextError!;
    return nextResponse!;
  }
}

class _FakeStorageSupabaseClient extends Fake implements SupabaseClient {
  final _FakeFunctionsClient fakeFunctions;
  _FakeStorageSupabaseClient(this.fakeFunctions);

  @override
  FunctionsClient get functions => fakeFunctions;
}

class _SpyHttpClient extends http.BaseClient {
  bool closed = false;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    throw UnimplementedError();
  }

  @override
  void close() {
    closed = true;
    super.close();
  }
}

void main() {
  late Directory tempDir;
  late File tempImage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cloudinary_test_');
    tempImage = File('${tempDir.path}/avatar.jpg');
    await tempImage.writeAsBytes(
      img.encodeJpg(img.Image(width: 2, height: 2)),
    );
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('CloudinaryStorageService.uploadMemberImage', () {
    test('uploads multipart POST to Cloudinary and returns secure_url on 200',
        () async {
      late http.Request capturedRequest;
      const expectedUrl =
          'https://res.cloudinary.com/gepiphg3/image/upload/v1/lions_gym/members/m1.jpg';

      final mockClient = MockClient((request) async {
        capturedRequest = request;
        return http.Response(
          jsonEncode({'secure_url': expectedUrl}),
          200,
        );
      });

      final fakeSupabase = _FakeStorageSupabaseClient(
        _FakeFunctionsClient()..nextError = Exception('unsigned test'),
      );
      final service = CloudinaryStorageService(
          mockClient, null, fakeSupabase, 'gepiphg3', 'Lions_gym');
      final result = await service.uploadMemberImage(tempImage, 'm1');

      expect(result, expectedUrl);
      expect(capturedRequest.method, 'POST');
      expect(
        capturedRequest.url.toString(),
        'https://api.cloudinary.com/v1_1/gepiphg3/image/upload',
      );
      final bodyText = utf8.decode(capturedRequest.bodyBytes, allowMalformed: true);
      expect(bodyText, contains('name="upload_preset"'));
      expect(bodyText, contains('Lions_gym'));
      expect(bodyText, contains('name="folder"'));
      expect(bodyText, contains('lions_gym/members'));
    });

    test('returns null on non-200 HTTP response', () async {
      final mockClient = MockClient((request) async {
        return http.Response('{"error":{"message":"Invalid preset"}}', 400);
      });

      final fakeSupabase = _FakeStorageSupabaseClient(
        _FakeFunctionsClient()..nextError = Exception('unsigned test'),
      );
      final service = CloudinaryStorageService(
          mockClient, null, fakeSupabase, 'gepiphg3', 'Lions_gym');
      final result = await service.uploadMemberImage(tempImage, 'm1');

      expect(result, isNull);
    });

    test('returns null when client throws an exception', () async {
      final mockClient = MockClient((request) async {
        throw const SocketException('Network unreachable');
      });

      final fakeSupabase = _FakeStorageSupabaseClient(
        _FakeFunctionsClient()..nextError = Exception('unsigned test'),
      );
      final service = CloudinaryStorageService(
          mockClient, null, fakeSupabase, 'gepiphg3', 'Lions_gym');
      final result = await service.uploadMemberImage(tempImage, 'm1');

      expect(result, isNull);
    });
  });

  group('CloudinaryStorageService.deleteImageByUrl', () {
    test('skips non-Cloudinary URLs without calling onDeleteViaEdge', () async {
      var called = false;
      final service = CloudinaryStorageService(
        MockClient((_) async => http.Response('', 200)),
        (_) async {
          called = true;
          return true;
        },
      );

      final result =
          await service.deleteImageByUrl('https://example.com/avatar.jpg');

      expect(result, isFalse);
      expect(called, isFalse);
    });

    test('invokes onDeleteViaEdge for cloudinary.com URLs and returns true',
        () async {
      String? deletedUrl;
      const targetUrl =
          'https://res.cloudinary.com/gepiphg3/image/upload/v1/lions_gym/members/m1.jpg';
      final service = CloudinaryStorageService(
        MockClient((_) async => http.Response('', 200)),
        (url) async {
          deletedUrl = url;
          return true;
        },
      );

      final result = await service.deleteImageByUrl(targetUrl);

      expect(result, isTrue);
      expect(deletedUrl, targetUrl);
    });

    test('returns false when onDeleteViaEdge throws an exception', () async {
      const targetUrl =
          'https://res.cloudinary.com/gepiphg3/image/upload/v1/lions_gym/members/m1.jpg';
      final service = CloudinaryStorageService(
        MockClient((_) async => http.Response('', 200)),
        (_) async => throw Exception('Edge function error'),
      );

      final result = await service.deleteImageByUrl(targetUrl);

      expect(result, isFalse);
    });
  });

  group('CloudinaryStorageService.optimizedUrl', () {
    test('injects f_auto,q_auto and thumbnail face-crop transforms', () {
      const raw =
          'https://res.cloudinary.com/gepiphg3/image/upload/v123/lions_gym/members/u1_1.jpg';
      final optimized = CloudinaryStorageService.optimizedUrl(
        raw,
        width: 200,
        height: 200,
        cropFace: true,
      );
      expect(
        optimized,
        'https://res.cloudinary.com/gepiphg3/image/upload/f_auto,q_auto,w_200,h_200,c_fill,g_face/v123/lions_gym/members/u1_1.jpg',
      );
    });

    test('injects c_limit when only width is specified', () {
      const raw =
          'https://res.cloudinary.com/gepiphg3/image/upload/v123/lions_gym/members/u1_1.jpg';
      final optimized = CloudinaryStorageService.optimizedUrl(raw, width: 600);
      expect(
        optimized,
        'https://res.cloudinary.com/gepiphg3/image/upload/f_auto,q_auto,w_600,c_limit/v123/lions_gym/members/u1_1.jpg',
      );
    });

    test('leaves already-transformed and non-Cloudinary URLs unchanged', () {
      const already =
          'https://res.cloudinary.com/gepiphg3/image/upload/f_auto,q_auto/v123/a.jpg';
      const nonCloudinary = 'https://example.com/avatar.jpg';
      expect(CloudinaryStorageService.optimizedUrl(already, width: 200), already);
      expect(
        CloudinaryStorageService.optimizedUrl(nonCloudinary, width: 200),
        nonCloudinary,
      );
    });

    test('extractPublicId and shouldDeleteReplacedImage handle overwrite vs replace',
        () {
      const oldV1 =
          'https://res.cloudinary.com/gepiphg3/image/upload/v100/lions_gym/members/m1.jpg';
      const newV2 =
          'https://res.cloudinary.com/gepiphg3/image/upload/v200/lions_gym/members/m1.jpg';
      const legacyTs =
          'https://res.cloudinary.com/gepiphg3/image/upload/v100/lions_gym/members/m1_170000.jpg';

      expect(
        CloudinaryStorageService.extractPublicId(oldV1),
        'lions_gym/members/m1',
      );
      expect(
        CloudinaryStorageService.extractPublicId('https://example.com/a.jpg'),
        isNull,
      );
      // Same public_id (signed overwrite) must NOT trigger delete
      expect(
        CloudinaryStorageService.shouldDeleteReplacedImage(oldV1, newV2),
        isFalse,
      );
      // Different public_id (migrating legacy timestamped asset) MUST delete old
      expect(
        CloudinaryStorageService.shouldDeleteReplacedImage(legacyTs, newV2),
        isTrue,
      );
      // Image removed MUST delete old
      expect(
        CloudinaryStorageService.shouldDeleteReplacedImage(oldV1, null),
        isTrue,
      );
      // Rollback skips deleting if it overwrote an existing member's same public_id
      expect(
        CloudinaryStorageService.shouldRollbackUploadedImage(newV2, oldV1),
        isFalse,
      );
      expect(
        CloudinaryStorageService.shouldRollbackUploadedImage(newV2, null),
        isTrue,
      );
    });
  });

  group('CloudinaryStorageService compression and user id', () {
    test('resizes oversized image to max 800px and includes memberId in public_id',
        () async {
      final large = img.Image(width: 1200, height: 1000);
      final largeFile = File('${tempDir.path}/large.png');
      await largeFile.writeAsBytes(img.encodePng(large));

      late http.Request capturedRequest;
      const expectedUrl =
          'https://res.cloudinary.com/gepiphg3/image/upload/v1/lions_gym/members/user-uuid-42_1.jpg';
      final mockClient = MockClient((request) async {
        capturedRequest = request;
        return http.Response(jsonEncode({'secure_url': expectedUrl}), 200);
      });

      final fakeSupabase = _FakeStorageSupabaseClient(
        _FakeFunctionsClient()..nextError = Exception('unsigned test'),
      );
      final service = CloudinaryStorageService(
          mockClient, null, fakeSupabase, 'gepiphg3', 'Lions_gym');
      final result = await service.uploadMemberImage(largeFile, 'user-uuid-42');

      expect(result, expectedUrl);
      final bodyText =
          utf8.decode(capturedRequest.bodyBytes, allowMalformed: true);
      expect(bodyText, contains('user-uuid-42_'));
      // Compressed JPEG should be much smaller than raw 1200x1000 PNG/uncompressed
      expect(capturedRequest.bodyBytes.length, lessThan(100000));
    });

    test('generateMemberId produces valid unique UUIDv4 strings', () {
      final uuidRegex = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      final id1 = CloudinaryStorageService.generateMemberId();
      final id2 = CloudinaryStorageService.generateMemberId();
      expect(id1, matches(uuidRegex));
      expect(id2, matches(uuidRegex));
      expect(id1, isNot(equals(id2)));
    });
  });

  group('CloudinaryStorageService signed upload', () {
    test('uses sign_upload Edge Function params with deterministic public_id and overwrite',
        () async {
      late http.Request capturedRequest;
      const expectedUrl =
          'https://res.cloudinary.com/signed-cloud/image/upload/v1/lions_gym/members/m-99.jpg';
      final fakeFunctions = _FakeFunctionsClient()
        ..nextResponse = FunctionResponse(
          status: 200,
          data: {
            'cloud_name': 'signed-cloud',
            'api_key': 'key-123',
            'timestamp': 1700000000,
            'signature': 'sig-abc',
            'folder': 'lions_gym/members',
            'public_id': 'm-99',
            'overwrite': true,
            'invalidate': true,
          },
        );
      final fakeSupabase = _FakeStorageSupabaseClient(fakeFunctions);
      final mockClient = MockClient((request) async {
        capturedRequest = request;
        return http.Response(jsonEncode({'secure_url': expectedUrl}), 200);
      });

      final service =
          CloudinaryStorageService(mockClient, null, fakeSupabase);
      final result = await service.uploadMemberImage(tempImage, 'm-99');

      expect(result, expectedUrl);
      expect(fakeFunctions.invokedBodies, [
        {'action': 'sign_upload', 'member_id': 'm-99'},
      ]);
      expect(
        capturedRequest.url.toString(),
        'https://api.cloudinary.com/v1_1/signed-cloud/image/upload',
      );
      final bodyText =
          utf8.decode(capturedRequest.bodyBytes, allowMalformed: true);
      expect(bodyText, contains('name="signature"'));
      expect(bodyText, contains('sig-abc'));
      expect(bodyText, contains('name="overwrite"'));
      expect(bodyText, contains('name="invalidate"'));
      expect(bodyText, contains('name="public_id"'));
      expect(bodyText, contains('m-99'));
    });
  });

  group('CloudinaryStorageService.dispose', () {
    test('does not close an externally injected shared http.Client', () {
      final sharedClient = _SpyHttpClient();
      final service = CloudinaryStorageService(sharedClient);

      service.dispose();

      expect(sharedClient.closed, isFalse);
    });
  });
}
