import 'dart:async';
import 'dart:io';

import 'package:classes/core/config/app_config_service.dart';
import 'package:classes/core/config/app_theme.dart';
import 'package:classes/core/config/gym_plans.dart';
import 'package:classes/core/supabase/result.dart';
import 'package:classes/core/utils/error_message_utils.dart';
import 'package:classes/features/auth/presentation/auth_providers.dart';
import 'package:classes/features/import/presentation/screens/csv_import_screen.dart';
import 'package:classes/features/members/domain/member.dart';
import 'package:classes/features/members/domain/member_repository.dart';
import 'package:classes/features/members/domain/membership_history.dart';
import 'package:classes/features/members/presentation/providers/member_providers.dart';
import 'package:classes/features/members/presentation/screens/home_screen.dart';
import 'package:classes/features/plans/presentation/providers/plan_providers.dart';
import 'package:classes/features/plans/presentation/screens/manage_plans_screen.dart';
import 'package:classes/features/whatsapp/data/whatsapp_backend_service.dart';
import 'package:classes/services/network_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _EmptyMemberRepository implements MemberRepository {
  @override
  Future<Result<List<Member>>> fetchAllMembers() async =>
      const Result.success([]);

  @override
  Future<Result<Member>> fetchMemberById(String id) async =>
      const Result.failure(Failure(message: 'Not found'));

  @override
  Future<Result<Member>> addMember(Member member, {String? planName}) async =>
      Result.success(member);

  @override
  Future<Result<Member>> updateMember(
    Member member, {
    bool recordHistory = false,
    String? planName,
  }) async =>
      Result.success(member);

  @override
  Future<Result<void>> deleteMember(String id) async =>
      const Result.success(null);

  @override
  Future<Result<void>> bulkUpsertMembers(List<Member> members) async =>
      const Result.success(null);

  @override
  Future<Result<List<MembershipHistory>>> fetchMembershipHistory(
          String memberId) async =>
      const Result.success([]);

  @override
  Future<Result<MembershipHistory>> addMembershipHistory(
          MembershipHistory history) async =>
      Result.success(history);
}

class _OfflineNetworkService extends Fake implements NetworkService {
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  @override
  Future<bool> checkConnection() async => false;

  @override
  Stream<bool> get connectionStatus => _controller.stream;
}

class _StaticPlansNotifier extends PlansNotifier {
  @override
  Future<List<GymPlan>> build() async => GymPlans.all;
}

Widget _wrapScreen(
  Widget child, {
  List<Override> overrides = const [],
}) {
  return ProviderScope(
    overrides: overrides,
    child: ScreenUtilInit(
      designSize: const Size(360, 690),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, _) => MaterialApp(
        theme: AppTheme.darkTheme,
        home: child,
      ),
    ),
  );
}

void main() {
  group('friendlyErrorMessage', () {
    test('maps SocketException, TimeoutException, AuthException, UserFacingException, and masks unknown exceptions',
        () {
      expect(
        friendlyErrorMessage(const SocketException('Failed host lookup')),
        'Unable to connect. Please check your internet connection.',
      );
      expect(
        friendlyErrorMessage(TimeoutException('Timed out')),
        'The request timed out. Please try again.',
      );
      expect(
        friendlyErrorMessage(const AuthException('Invalid login credentials')),
        'Invalid login credentials',
      );
      expect(
        friendlyErrorMessage(const WhatsAppBackendException('Bot offline')),
        'Bot offline',
      );
      expect(
        friendlyErrorMessage(Exception('Custom failure')),
        'Something went wrong. Please try again.',
      );
    });
  });

  group('Widget smoke tests for fixed UI flows', () {
    testWidgets('HomeScreen keeps AppBar menu accessible when offline with empty members',
        (tester) async {
      await tester.pumpWidget(
        _wrapScreen(
          const HomeScreen(),
          overrides: [
            memberRepositoryProvider.overrideWithValue(_EmptyMemberRepository()),
            networkServiceProvider.overrideWithValue(_OfflineNetworkService()),
            plansProvider.overrideWith(_StaticPlansNotifier.new),
            currentUserProvider.overrideWithValue(null),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppBar), findsOneWidget);
      expect(find.text('NO INTERNET CONNECTION'), findsOneWidget);
      expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
      expect(find.byIcon(Icons.more_vert), findsNothing);
    });

    testWidgets('ManagePlansScreen renders active plans from plansProvider',
        (tester) async {
      await tester.pumpWidget(
        _wrapScreen(
          const ManagePlansScreen(),
          overrides: [
            plansProvider.overrideWith(_StaticPlansNotifier.new),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('MEMBERSHIP PLANS'), findsOneWidget);
      expect(find.text('Weight Monthly'), findsOneWidget);
      expect(find.text('NEW PLAN'), findsOneWidget);
    });

    testWidgets('CsvImportScreen reads defaultSheetExportUrl from appConfigProvider',
        (tester) async {
      await tester.pumpWidget(
        _wrapScreen(
          const CsvImportScreen(),
          overrides: [
            appConfigProvider.overrideWith(
              (ref) async => const AppConfig(
                defaultSheetExportUrl: 'https://docs.google.com/spreadsheets/d/test/export?format=csv',
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('IMPORT SHEET / CSV'), findsOneWidget);
      expect(
        find.text('https://docs.google.com/spreadsheets/d/test/export?format=csv'),
        findsOneWidget,
      );
    });
  });
}
