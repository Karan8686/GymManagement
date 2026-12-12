import 'dart:async';

import 'package:classes/core/config/app_theme.dart';
import 'package:classes/features/whatsapp/data/whatsapp_backend_service.dart';
import 'package:classes/features/whatsapp/presentation/providers/whatsapp_providers.dart';
import 'package:classes/features/whatsapp/presentation/screens/whatsapp_admin_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAdminWhatsAppBackendService extends Fake
    implements WhatsAppBackendService {
  Completer<WhatsAppConnectionStatus>? connectCompleter;
  int sendDueRemindersCalls = 0;

  @override
  bool get isConfigured => true;

  @override
  Future<WhatsAppConnectionStatus> getStatus() async {
    return const WhatsAppConnectionStatus(
      status: 'connected',
      connected: true,
      linkedPhone: '+919876543210',
    );
  }

  @override
  Future<List<WhatsAppReminderLog>> getLogs({int limit = 50}) async {
    return const [];
  }

  @override
  Future<WhatsAppConnectionStatus> connect() async {
    if (connectCompleter != null) return connectCompleter!.future;
    return getStatus();
  }

  @override
  Future<Map<String, dynamic>> sendDueReminders() async {
    sendDueRemindersCalls++;
    return {'queued': true};
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
      'Reconnect shows spinner only on Reconnect button, not Send Due Reminders Now',
      (tester) async {
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final connectCompleter = Completer<WhatsAppConnectionStatus>();
    final fakeService = _FakeAdminWhatsAppBackendService()
      ..connectCompleter = connectCompleter;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          whatsappBackendServiceProvider.overrideWithValue(fakeService),
          baileysAutoSendProvider.overrideWith(BaileysAutoSendNotifier.new),
        ],
        child: ScreenUtilInit(
          designSize: const Size(600, 1000),
          minTextAdapt: true,
          splitScreenMode: true,
          builder: (context, _) => MaterialApp(
            theme: AppTheme.darkTheme,
            home: const WhatsAppAdminScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Reconnect'));
    await tester.tap(find.text('Reconnect'));
    await tester.pump();

    // Only one CircularProgressIndicator should be visible (on Reconnect),
    // and Send Due Reminders Now should still show its send icon.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.send_rounded), findsOneWidget);

    connectCompleter.complete(
      const WhatsAppConnectionStatus(status: 'connected', connected: true),
    );
    await tester.pumpAndSettle();
  });

  testWidgets(
      'Send Due Reminders Now invalidates whatsappLogsProvider and sentMemberDueKeysProvider',
      (tester) async {
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeService = _FakeAdminWhatsAppBackendService();
    var sentKeysBuilds = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          whatsappBackendServiceProvider.overrideWithValue(fakeService),
          baileysAutoSendProvider.overrideWith(BaileysAutoSendNotifier.new),
          sentMemberDueKeysProvider.overrideWith((ref) async {
            sentKeysBuilds++;
            return const {};
          }),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            ref.watch(sentMemberDueKeysProvider);
            return ScreenUtilInit(
              designSize: const Size(600, 1000),
              minTextAdapt: true,
              splitScreenMode: true,
              builder: (context, _) => MaterialApp(
                theme: AppTheme.darkTheme,
                home: const WhatsAppAdminScreen(),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(sentKeysBuilds, 1);

    await tester.ensureVisible(find.text('Send Due Reminders Now'));
    await tester.tap(find.text('Send Due Reminders Now'));
    await tester.pump();
    // Advance past the 2-second delayed refresh timer as well.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(fakeService.sendDueRemindersCalls, 1);
    expect(sentKeysBuilds, greaterThanOrEqualTo(2));
  });
}
