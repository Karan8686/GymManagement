import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/config/app_motion.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/config/theme_mode_provider.dart';
import '../../../../core/utils/error_message_utils.dart';
import '../../../auth/presentation/auth_providers.dart';
import '../../../import/presentation/screens/csv_import_screen.dart';
import '../../../members/presentation/providers/member_providers.dart';
import '../../../plans/presentation/screens/manage_plans_screen.dart';
import '../../../whatsapp/presentation/screens/whatsapp_admin_screen.dart';
import '../../../whatsapp/presentation/widgets/whatsapp_icon.dart';

/// Dedicated settings screen housing account info, theme mode, admin tools,
/// data cache actions, and session controls.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _isReloading = false;

  Future<bool> _refreshMembers() async {
    await ref.read(memberListProvider.notifier).refresh();
    if (!mounted) return false;
    return !ref.read(memberListProvider).hasError;
  }

  Future<void> _handleReloadMembers() async {
    if (_isReloading) return;
    setState(() => _isReloading = true);
    try {
      final reloadOk = await _refreshMembers();
      if (!mounted) return;
      await Fluttertoast.showToast(
        msg: reloadOk ? 'Members reloaded' : 'Failed to reload members',
        backgroundColor: reloadOk ? Colors.green : Colors.red,
        toastLength: Toast.LENGTH_SHORT,
      );
    } finally {
      if (mounted) {
        setState(() => _isReloading = false);
      }
    }
  }

  Future<void> _handleClearImageCache() async {
    if (_isReloading) return;
    setState(() => _isReloading = true);
    try {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      final cacheReloadOk = await _refreshMembers();
      if (!mounted) return;
      await Fluttertoast.showToast(
        msg: cacheReloadOk
            ? 'Image cache cleared & members reloaded'
            : 'Image cache cleared, but failed to reload members',
        backgroundColor: cacheReloadOk ? Colors.green : Colors.red,
        toastLength: Toast.LENGTH_SHORT,
      );
    } finally {
      if (mounted) {
        setState(() => _isReloading = false);
      }
    }
  }

  Future<void> _handleSignOut() async {
    final colors = context.appColors;
    final confirm = await showModal<bool>(
      context: context,
      configuration: const FadeScaleTransitionConfiguration(),
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign Out'),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.background,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;
    try {
      await ref.read(authControllerProvider.notifier).signOut();
      if (mounted && Navigator.canPop(context)) {
        Navigator.pop(context);
      }
    } catch (e) {
      if (!mounted) return;
      await Fluttertoast.showToast(
        msg: friendlyErrorMessage(e, tag: 'SignOut'),
        backgroundColor: Colors.red,
        toastLength: Toast.LENGTH_SHORT,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final user = ref.watch(currentUserProvider);
    final themeMode =
        ref.watch(themeModeProvider).valueOrNull ?? ThemeMode.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1.h),
          child: Divider(
            height: 1.h,
            thickness: 1.h,
            color: colors.divider,
          ),
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 32.h),
        children: [
          _SectionLabel(label: 'ACCOUNT', colors: colors),
          SizedBox(height: 8.h),
          _SettingsCard(
            colors: colors,
            child: Padding(
              padding: EdgeInsets.all(14.w),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 20.w,
                        backgroundColor: colors.primary.withValues(alpha: 0.15),
                        child: Icon(
                          Icons.person_outline_rounded,
                          color: colors.primary,
                          size: 20.w,
                        ),
                      ),
                      SizedBox(width: 12.w),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Signed in as',
                              style: TextStyle(
                                fontSize: 11.sp,
                                color: colors.mutedText,
                              ),
                            ),
                            SizedBox(height: 2.h),
                            Text(
                              user?.email ?? 'Unknown',
                              style: TextStyle(
                                fontSize: 14.sp,
                                fontWeight: FontWeight.w600,
                                color: colors.onSurface,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (user?.id != null && user!.id.isNotEmpty) ...[
                    SizedBox(height: 10.h),
                    Text(
                      'UID: ${user.id}',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 10.sp,
                        color: colors.mutedText,
                      ),
                    ),
                  ],
                  SizedBox(height: 12.h),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 10.w,
                      vertical: 8.h,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8.w),
                      border: Border.all(
                        color: colors.primary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_circle,
                          color: colors.primary,
                          size: 16.w,
                        ),
                        SizedBox(width: 8.w),
                        Text(
                          'Connected to Supabase',
                          style: TextStyle(
                            fontSize: 12.sp,
                            color: colors.onSurface,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: 20.h),
          _SectionLabel(label: 'APPEARANCE', colors: colors),
          SizedBox(height: 8.h),
          _SettingsCard(
            colors: colors,
            child: Padding(
              padding: EdgeInsets.all(14.w),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Theme Mode',
                    style: TextStyle(
                      fontSize: 14.sp,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                  SizedBox(height: 4.h),
                  Text(
                    'Choose Dark, Light, or follow your device setting.',
                    style: TextStyle(
                      fontSize: 12.sp,
                      color: colors.mutedText,
                    ),
                  ),
                  SizedBox(height: 12.h),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.dark,
                          icon: Icon(Icons.dark_mode_outlined),
                          label: Text('Dark'),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.light,
                          icon: Icon(Icons.light_mode_outlined),
                          label: Text('Light'),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.system,
                          icon: Icon(Icons.brightness_auto_outlined),
                          label: Text('System'),
                        ),
                      ],
                      selected: <ThemeMode>{themeMode},
                      onSelectionChanged: (selection) {
                        if (selection.isEmpty) return;
                        ref
                            .read(themeModeProvider.notifier)
                            .setThemeMode(selection.first);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: 20.h),
          _SectionLabel(label: 'GYM & OPERATIONS', colors: colors),
          SizedBox(height: 8.h),
          _SettingsCard(
            colors: colors,
            child: Column(
              children: [
                _SettingsTile(
                  colors: colors,
                  icon: Icon(
                    Icons.card_membership_outlined,
                    size: 20.w,
                    color: colors.onSurface,
                  ),
                  title: 'Manage Plans',
                  subtitle: 'Create, edit, and price membership plans',
                  onTap: () {
                    Navigator.push(
                      context,
                      SharedAxisPageRoute(
                        builder: (_) => const ManagePlansScreen(),
                        transitionType: SharedAxisTransitionType.horizontal,
                      ),
                    );
                  },
                ),
                Divider(height: 1, color: colors.divider),
                _SettingsTile(
                  colors: colors,
                  icon: WhatsAppIcon(
                    size: 20.w,
                    color: const Color(0xFF25D366),
                  ),
                  title: 'WhatsApp Automation',
                  subtitle: 'Connection status, auto-send & reminder logs',
                  onTap: () {
                    Navigator.push(
                      context,
                      SharedAxisPageRoute(
                        builder: (_) => const WhatsAppAdminScreen(),
                        transitionType: SharedAxisTransitionType.horizontal,
                      ),
                    );
                  },
                ),
                Divider(height: 1, color: colors.divider),
                _SettingsTile(
                  colors: colors,
                  icon: Icon(
                    Icons.cloud_upload_outlined,
                    size: 20.w,
                    color: colors.onSurface,
                  ),
                  title: 'Import CSV / Google Sheet',
                  subtitle: 'Bulk import or sync member records',
                  onTap: () {
                    Navigator.push(
                      context,
                      SharedAxisPageRoute(
                        builder: (_) => const CsvImportScreen(),
                        transitionType: SharedAxisTransitionType.horizontal,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          SizedBox(height: 20.h),
          _SectionLabel(label: 'DATA & CACHE', colors: colors),
          SizedBox(height: 8.h),
          _SettingsCard(
            colors: colors,
            child: Column(
              children: [
                _SettingsTile(
                  colors: colors,
                  icon: Icon(
                    Icons.cloud_sync,
                    size: 20.w,
                    color: colors.onSurface,
                  ),
                  title: 'Reload Members',
                  subtitle: 'Fetch latest member list from Supabase',
                  trailing: _isReloading
                      ? SizedBox(
                          width: 16.w,
                          height: 16.w,
                          child: const CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                  onTap: _isReloading ? null : _handleReloadMembers,
                ),
                Divider(height: 1, color: colors.divider),
                _SettingsTile(
                  colors: colors,
                  icon: Icon(
                    Icons.image_not_supported_outlined,
                    size: 20.w,
                    color: colors.onSurface,
                  ),
                  title: 'Clear Image Cache',
                  subtitle: 'Purge cached avatars and reload members',
                  onTap: _isReloading ? null : _handleClearImageCache,
                ),
              ],
            ),
          ),
          SizedBox(height: 20.h),
          _SectionLabel(label: 'SESSION', colors: colors),
          SizedBox(height: 8.h),
          _SettingsCard(
            colors: colors,
            child: _SettingsTile(
              colors: colors,
              icon: Icon(
                Icons.logout,
                size: 20.w,
                color: colors.error,
              ),
              title: 'Sign Out',
              titleColor: colors.error,
              subtitle: 'Sign out of your account on this device',
              showChevron: false,
              onTap: _handleSignOut,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label, required this.colors});

  final String label;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: 4.w),
      child: Text(
        label,
        style: GoogleFonts.jetBrainsMono(
          fontSize: 11.sp,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.1,
          color: colors.mutedText,
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.colors, required this.child});

  final AppColors colors;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: colors.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.w),
        side: BorderSide(color: colors.subtleBorder, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.colors,
    required this.icon,
    required this.title,
    this.subtitle,
    this.titleColor,
    this.trailing,
    this.showChevron = true,
    this.onTap,
  });

  final AppColors colors;
  final Widget icon;
  final String title;
  final String? subtitle;
  final Color? titleColor;
  final Widget? trailing;
  final bool showChevron;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: icon,
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14.sp,
          fontWeight: FontWeight.w500,
          color: titleColor ?? colors.onSurface,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle!,
              style: TextStyle(fontSize: 12.sp, color: colors.mutedText),
            )
          : null,
      trailing: trailing ??
          (showChevron
              ? Icon(
                  Icons.chevron_right_rounded,
                  size: 20.w,
                  color: colors.mutedText,
                )
              : null),
      onTap: onTap,
    );
  }
}
