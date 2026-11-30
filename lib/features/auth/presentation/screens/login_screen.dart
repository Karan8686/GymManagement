import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../services/network_service.dart';
import '../auth_providers.dart';
import 'no_network_screen.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final NetworkService _networkService = NetworkService();
  StreamSubscription<bool>? _networkSubscription;
  bool _isNetworkConnected = true;

  @override
  void initState() {
    super.initState();
    _checkNetworkStatus();
    _networkSubscription = _networkService.connectionStatus.listen((connected) {
      if (mounted) {
        setState(() => _isNetworkConnected = connected);
      }
    });
  }

  @override
  void dispose() {
    _networkSubscription?.cancel();
    super.dispose();
  }

  Future<void> _checkNetworkStatus() async {
    final isConnected = await _networkService.checkConnection();
    if (mounted) {
      setState(() => _isNetworkConnected = isConnected);
    }
  }

  Future<void> _signInWithGoogle() async {
    await ref.read(authControllerProvider.notifier).signInWithGoogle();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isNetworkConnected) {
      return NoNetworkScreen(onRetry: _checkNetworkStatus);
    }

    final authState = ref.watch(authControllerProvider);
    final isLoading = authState.isLoading;
    final errorMessage = authState.hasError ? authState.error.toString() : null;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(24.w),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(height: 24.h),

                // App Logo
                Container(
                  width: 96.w,
                  height: 96.w,
                  decoration: BoxDecoration(
                    color: AppTheme.primary,
                    borderRadius: BorderRadius.circular(20.w),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.primary.withValues(alpha: 0.25),
                        blurRadius: 24,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Icon(
                      Icons.fitness_center_rounded,
                      size: 48.w,
                      color: AppTheme.onPrimary,
                    ),
                  ),
                ),
                SizedBox(height: 28.h),

                // App Title
                Text(
                  'LIONS GYMS',
                  style: GoogleFonts.anton(
                    fontSize: 34.sp,
                    color: AppTheme.primary,
                    letterSpacing: 2,
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 8.h),

                // App Description
                Text(
                  'Manage gym memberships and fees\nwith cloud sync',
                  style: TextStyle(
                    fontSize: 14.sp,
                    color: AppTheme.mutedText,
                    height: 1.5,
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 36.h),

                // Error Message
                if (errorMessage != null) ...[
                  Container(
                    padding: EdgeInsets.all(14.w),
                    decoration: BoxDecoration(
                      color: AppTheme.error.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8.w),
                      border: Border.all(
                        color: AppTheme.error.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline,
                          color: AppTheme.error,
                          size: 20.w,
                        ),
                        SizedBox(width: 12.w),
                        Expanded(
                          child: Text(
                            errorMessage,
                            style: TextStyle(
                              color: AppTheme.error,
                              fontSize: 13.sp,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 20.h),
                ],

                // Google Sign-In Button
                SizedBox(
                  width: double.infinity,
                  height: 52.h,
                  child: FilledButton.icon(
                    onPressed: isLoading ? null : _signInWithGoogle,
                    icon: isLoading
                        ? SizedBox(
                            width: 18.w,
                            height: 18.w,
                            child: const CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                AppTheme.onPrimary,
                              ),
                            ),
                          )
                        : Icon(Icons.login_rounded, size: 20.w),
                    label: Text(
                      isLoading ? 'SIGNING IN...' : 'CONTINUE WITH GOOGLE',
                      style: GoogleFonts.anton(
                        fontSize: 15.sp,
                        letterSpacing: 1,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: AppTheme.onPrimary,
                      disabledBackgroundColor:
                          AppTheme.primary.withValues(alpha: 0.6),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8.w),
                      ),
                    ),
                  ),
                ),
                SizedBox(height: 36.h),

                // Features Card
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(20.w),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(12.w),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'FEATURES',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 11.sp,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.mutedText,
                          letterSpacing: 1,
                        ),
                      ),
                      SizedBox(height: 18.h),
                      _buildFeatureItem(
                        Icons.upload_file_outlined,
                        'Import CSV & Sheets',
                        'Import member data from Google Sheets or CSV files',
                      ),
                      SizedBox(height: 14.h),
                      _buildFeatureItem(
                        Icons.search,
                        'Search & Filter',
                        'Find members by name, phone, or expiry range',
                      ),
                      SizedBox(height: 14.h),
                      _buildFeatureItem(
                        Icons.edit_outlined,
                        'Manage Members',
                        'Add, edit, or renew memberships in seconds',
                      ),
                      SizedBox(height: 14.h),
                      _buildFeatureItem(
                        Icons.cloud_sync_outlined,
                        'Cloud Sync',
                        'Your data is automatically backed up to Supabase',
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 24.h),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureItem(IconData icon, String title, String description) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: EdgeInsets.all(8.w),
          decoration: BoxDecoration(
            color: AppTheme.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8.w),
          ),
          child: Icon(
            icon,
            color: AppTheme.primary,
            size: 18.w,
          ),
        ),
        SizedBox(width: 14.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: AppTheme.onSurface,
                  fontWeight: FontWeight.w600,
                  fontSize: 14.sp,
                ),
              ),
              SizedBox(height: 2.h),
              Text(
                description,
                style: TextStyle(
                  color: AppTheme.mutedText,
                  fontSize: 12.sp,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
