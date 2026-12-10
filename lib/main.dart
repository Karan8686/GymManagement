import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/app_theme.dart';
import 'core/config/env.dart';
import 'features/auth/presentation/screens/auth_gate.dart';
import 'services/network_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Env.validate();

  await Supabase.initialize(
    url: Env.supabaseUrl,
    publishableKey: Env.supabaseAnonKey,
  );

  await NetworkService().initialize();

  runApp(
    ProviderScope(
      child: ScreenUtilInit(
        designSize: const Size(360, 690),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (context, child) => const LionsGymApp(),
      ),
    ),
  );
}

class LionsGymApp extends StatelessWidget {
  const LionsGymApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lions Gym',
      theme: AppTheme.darkTheme,
      builder: (context, child) {
        ScreenUtil.ensureScreenSize();
        final textScaler = MediaQuery.textScalerOf(context).clamp(
          minScaleFactor: 0.85,
          maxScaleFactor: 1.35,
        );
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: textScaler),
          child: child!,
        );
      },
      home: const AuthGate(),
      debugShowCheckedModeBanner: false,
    );
  }
}
