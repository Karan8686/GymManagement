import 'package:classes/features/members/domain/member.dart';
import 'package:classes/features/whatsapp/data/whatsapp_backend_service.dart';
import 'package:classes/features/whatsapp/presentation/providers/whatsapp_providers.dart';
import 'package:classes/features/whatsapp/presentation/whatsapp_sharing_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBackendService extends Fake implements WhatsAppBackendService {
  bool sendCalled = false;
  WhatsAppSendResult result = const WhatsAppSendResult(ok: true, statusCode: 200);

  @override
  bool get isConfigured => true;

  @override
  Future<WhatsAppSendResult> sendToMember({
    required String memberId,
    required String phone,
    String? message,
    bool attachQr = true,
  }) async {
    sendCalled = true;
    return result;
  }
}

class _FixedAutoSendNotifier extends BaileysAutoSendNotifier {
  final bool enabled;
  _FixedAutoSendNotifier(this.enabled);

  @override
  Future<bool> build() async => enabled;
}

Member _sampleMember() => Member(
      id: 'mem-1',
      srNo: '1',
      name: 'Ravi Kumar',
      contactNumber: '9876543210',
      membershipFees: 1000,
      membershipExpiryDate: DateTime(2026, 12, 15),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const urlLauncherChannel = MethodChannel('plugins.flutter.io/url_launcher');
  const toastChannel = MethodChannel('PonnamKarthik/fluttertoast');

  late List<ShareParams> shareCalls;
  late List<MethodCall> urlLauncherCalls;
  late List<String> copiedTexts;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    shareCalls = [];
    urlLauncherCalls = [];
    copiedTexts = [];

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = Map<Object?, Object?>.from(call.arguments as Map);
        copiedTexts.add(args['text']?.toString() ?? '');
        return null;
      }
      return null;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(toastChannel, (_) async => true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(urlLauncherChannel, (call) async {
      urlLauncherCalls.add(call);
      if (call.method == 'canLaunch') return true;
      if (call.method == 'launch' || call.method == 'launchUrl') return true;
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(urlLauncherChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(toastChannel, null);
  });

  Future<BuildContext> pumpHost(
    WidgetTester tester, {
    required bool autoSendEnabled,
    required Future<void> Function(
            WhatsAppSharingService service, BuildContext context)
        onReady,
    bool isMobile = true,
    Future<ShareResult> Function(ShareParams params)? shareInvoker,
  }) async {
    late BuildContext captured;
    Future<void>? pendingAction;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          baileysAutoSendProvider.overrideWith(
            () => _FixedAutoSendNotifier(autoSendEnabled),
          ),
          whatsAppSharingServiceProvider.overrideWith(
            (ref) => WhatsAppSharingService(
              ref,
              isMobilePlatform: () => isMobile,
              qrFilePathProvider: () async => '/tmp/lions_gym_payment_qr.jpg',
              shareInvoker: (params) async {
                shareCalls.add(params);
                if (shareInvoker != null) return shareInvoker(params);
                return const ShareResult(
                  'com.whatsapp',
                  ShareResultStatus.success,
                );
              },
            ),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                captured = context;
                final service = ref.read(whatsAppSharingServiceProvider);
                return ElevatedButton(
                  onPressed: () {
                    pendingAction = onReady(service, context);
                  },
                  child: const Text('Send'),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send'));
    await tester.pump();
    await tester.runAsync(() async {
      await pendingAction?.timeout(const Duration(seconds: 2));
    });
    await tester.pumpAndSettle();
    return captured;
  }

  testWidgets('uses Baileys auto-send when enabled and skips share sheet fallback',
      (tester) async {
    final backend = _FakeBackendService();
    var callbackFired = false;

    await pumpHost(
      tester,
      autoSendEnabled: true,
      onReady: (service, context) => service.sendWhatsApp(
        context,
        _sampleMember(),
        backendService: backend,
        onAutoSendSuccess: () => callbackFired = true,
      ),
    );

    expect(backend.sendCalled, isTrue);
    expect(callbackFired, isTrue);
    expect(shareCalls, isEmpty);
    expect(urlLauncherCalls, isEmpty);
  });

  testWidgets(
      'copies member phone number and shares QR + message via share_plus when Baileys is off on mobile',
      (tester) async {
    await pumpHost(
      tester,
      autoSendEnabled: false,
      onReady: (service, context) =>
          service.sendWhatsApp(context, _sampleMember()),
    );

    expect(copiedTexts, ['9876543210']);
    expect(shareCalls, hasLength(1));
    expect(
      shareCalls.single.files?.map((f) => f.path).toList(),
      ['/tmp/lions_gym_payment_qr.jpg'],
    );
    expect(shareCalls.single.text, contains('Ravi Kumar'));
    expect(urlLauncherCalls, isEmpty);
  });

  testWidgets(
      'falls back to wa.me url_launcher when Baileys fails and share_plus is unavailable',
      (tester) async {
    final backend = _FakeBackendService()
      ..result = const WhatsAppSendResult(
        ok: false,
        statusCode: 503,
        error: 'Offline',
      );

    await pumpHost(
      tester,
      autoSendEnabled: true,
      shareInvoker: (_) async => const ShareResult(
        '',
        ShareResultStatus.unavailable,
      ),
      onReady: (service, context) => service.sendWhatsApp(
        context,
        _sampleMember(),
        backendService: backend,
      ),
    );

    expect(backend.sendCalled, isTrue);
    expect(copiedTexts, ['9876543210']);
    expect(shareCalls, hasLength(1));
    expect(
      urlLauncherCalls.any(
        (c) =>
            (c.method == 'launch' || c.method == 'launchUrl') &&
            c.arguments.toString().contains('https://wa.me/919876543210'),
      ),
      isTrue,
    );
  });
}
