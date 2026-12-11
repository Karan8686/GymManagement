import 'dart:async';

import 'package:classes/core/config/app_motion.dart';
import 'package:classes/core/config/app_theme.dart';
import 'package:classes/features/auth/presentation/auth_providers.dart';
import 'package:classes/features/auth/presentation/screens/auth_gate.dart';
import 'package:classes/features/auth/presentation/screens/login_screen.dart';
import 'package:classes/features/auth/presentation/screens/no_network_screen.dart';
import 'package:classes/services/network_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeNetworkService extends Fake implements NetworkService {
  bool connected;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  _FakeNetworkService({this.connected = true});

  @override
  Future<bool> checkConnection() async => connected;

  @override
  Stream<bool> get connectionStatus => _controller.stream;
}

Widget _wrapWithApp(
  Widget child, {
  List<Override> overrides = const [],
  Size size = const Size(360, 690),
}) {
  return ProviderScope(
    overrides: overrides,
    child: ScreenUtilInit(
      designSize: const Size(360, 690),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, _) => MediaQuery(
        data: MediaQueryData(size: size),
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: child,
        ),
      ),
    ),
  );
}

void main() {
  group('AuthGate', () {
    testWidgets('shows ExpressiveLoader while auth state stream is loading',
        (tester) async {
      final controller = StreamController<AuthState>();
      addTearDown(controller.close);

      await tester.pumpWidget(
        _wrapWithApp(
          const AuthGate(),
          overrides: [
            authStateChangesProvider.overrideWith((ref) => controller.stream),
            isAuthenticatedProvider.overrideWithValue(false),
          ],
        ),
      );
      await tester.pump();

      expect(find.byType(ExpressiveLoader), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
    });

    testWidgets('shows LoginScreen when unauthenticated and auth stream emits',
        (tester) async {
      final fakeNet = _FakeNetworkService(connected: true);

      await tester.pumpWidget(
        _wrapWithApp(
          const AuthGate(),
          overrides: [
            authStateChangesProvider.overrideWith(
              (ref) => Stream.value(
                const AuthState(AuthChangeEvent.signedOut, null),
              ),
            ),
            isAuthenticatedProvider.overrideWithValue(false),
            networkServiceProvider.overrideWithValue(fakeNet),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('LIONS GYMS'), findsOneWidget);
    });

    testWidgets('shows error state with RETRY when auth stream emits error',
        (tester) async {
      await tester.pumpWidget(
        _wrapWithApp(
          const AuthGate(),
          overrides: [
            authStateChangesProvider.overrideWith(
              (ref) => Stream<AuthState>.error(Exception('Auth failure')),
            ),
            isAuthenticatedProvider.overrideWithValue(false),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Authentication check failed'), findsOneWidget);
      expect(find.text('RETRY'), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
    });
  });

  group('NoNetworkScreen', () {
    testWidgets('renders without overflow on small 320x480 viewport',
        (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var retried = false;
      await tester.pumpWidget(
        _wrapWithApp(
          NoNetworkScreen(onRetry: () => retried = true),
          size: const Size(320, 480),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('NO INTERNET CONNECTION'), findsOneWidget);

      await tester.tap(find.text('RETRY CONNECTION'));
      await tester.pump();
      expect(retried, isTrue);
    });
  });
}
