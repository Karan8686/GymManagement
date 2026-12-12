import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/utils/error_message_utils.dart';
import '../../../../utils/logger.dart';
import '../../data/whatsapp_backend_service.dart';
import '../providers/whatsapp_providers.dart';

/// Admin screen for managing Baileys WhatsApp automation, connection status,
/// Web QR linking, manual reminder triggers, and recent delivery logs.
class WhatsAppAdminScreen extends ConsumerStatefulWidget {
  const WhatsAppAdminScreen({super.key});

  @override
  ConsumerState<WhatsAppAdminScreen> createState() =>
      _WhatsAppAdminScreenState();
}

class _WhatsAppAdminScreenState extends ConsumerState<WhatsAppAdminScreen> {
  static final DateFormat _logDateFormat = DateFormat('MMM d, h:mm a');
  String? _activeAction;
  Timer? _delayedRefreshTimer;

  bool get _isBusy => _activeAction != null;

  @override
  void dispose() {
    _delayedRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshAll() async {
    try {
      await Future.wait([
        ref.refresh(whatsappStatusProvider.future),
        ref.refresh(whatsappLogsProvider.future),
      ]);
    } catch (e) {
      Logger.w('WhatsAppAdminScreen', 'Error refreshing status/logs', e);
    }
  }

  Future<void> _runAction(
    Future<void> Function(WhatsAppBackendService service) action, {
    required String actionKey,
    required String successMessage,
    bool refreshLogs = false,
  }) async {
    if (_isBusy) return;
    setState(() => _activeAction = actionKey);
    try {
      final service = ref.read(whatsappBackendServiceProvider);
      await action(service);
      if (!mounted) return;
      ref.invalidate(whatsappStatusProvider);
      if (refreshLogs) {
        ref.invalidate(whatsappLogsProvider);
        ref.invalidate(sentMemberDueKeysProvider);
        _delayedRefreshTimer?.cancel();
        _delayedRefreshTimer = Timer(const Duration(seconds: 2), () {
          if (!mounted) return;
          ref.invalidate(whatsappLogsProvider);
          ref.invalidate(sentMemberDueKeysProvider);
        });
      }
      _showToast(successMessage, isError: false);
    } on WhatsAppBackendException catch (e) {
      if (mounted) _showToast(e.message, isError: true);
    } catch (e) {
      if (mounted) {
        _showToast(friendlyErrorMessage(e, tag: 'WhatsAppAdmin'), isError: true);
      }
    } finally {
      if (mounted) setState(() => _activeAction = null);
    }
  }

  Future<void> _openWebQr() async {
    try {
      final service = ref.read(whatsappBackendServiceProvider);
      final uri = Uri.parse(service.webQrUrl);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else if (mounted) {
        _showToast('Could not open Web QR URL', isError: true);
      }
    } on WhatsAppBackendException catch (e) {
      if (mounted) _showToast(e.message, isError: true);
    } catch (e) {
      Logger.w('WhatsAppAdminScreen', 'Error opening Web QR URL', e);
      if (mounted) _showToast('Could not open Web QR URL', isError: true);
    }
  }

  void _showToast(String message, {required bool isError}) {
    Fluttertoast.showToast(
      msg: message,
      gravity: ToastGravity.BOTTOM,
      backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade700,
      textColor: Colors.white,
    );
  }

  @override
  Widget build(BuildContext context) {
    final autoSendAsync = ref.watch(baileysAutoSendProvider);
    final statusAsync = ref.watch(whatsappStatusProvider);
    final logsAsync = ref.watch(whatsappLogsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('WHATSAPP AUTOMATION'),
        actions: [
          IconButton(
            tooltip: 'Refresh status & logs',
            onPressed: _isBusy ? null : _refreshAll,
            icon: Icon(Icons.refresh, size: 22.w),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: context.appColors.primary,
        backgroundColor: context.appColors.surfaceContainer,
        onRefresh: _refreshAll,
        child: ListView(
          padding: EdgeInsets.all(16.w),
          children: [
            _buildAutoSendCard(autoSendAsync),
            SizedBox(height: 14.h),
            _buildStatusCard(statusAsync),
            SizedBox(height: 14.h),
            _buildActionsCard(),
            SizedBox(height: 18.h),
            _buildLogsHeader(logsAsync),
            SizedBox(height: 8.h),
            _buildLogsList(logsAsync),
          ],
        ),
      ),
    );
  }

  Widget _buildAutoSendCard(AsyncValue<bool> autoSendAsync) {
    final isEnabled = autoSendAsync.valueOrNull ?? false;

    return Card(
      child: SwitchListTile(
        contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 6.h),
        activeThumbColor: context.appColors.onPrimary,
        activeTrackColor: context.appColors.primary,
        title: Text(
          'Use Baileys Auto-Send',
          style: GoogleFonts.inter(
            fontSize: 15.sp,
            fontWeight: FontWeight.w600,
            color: context.appColors.onSurface,
          ),
        ),
        subtitle: Padding(
          padding: EdgeInsets.only(top: 4.h),
          child: Text(
            isEnabled
                ? 'ON — Tapping WhatsApp on a member sends automatically via Baileys (falls back to direct WhatsApp on failure).'
                : 'OFF — Tapping WhatsApp opens that member\'s direct WhatsApp chat.',
            style: GoogleFonts.inter(
              fontSize: 12.sp,
              color: context.appColors.mutedText,
            ),
          ),
        ),
        value: isEnabled,
        onChanged: (val) =>
            ref.read(baileysAutoSendProvider.notifier).setEnabled(val),
      ),
    );
  }

  Widget _buildStatusCard(AsyncValue<WhatsAppConnectionStatus> statusAsync) {
    return Card(
      child: Padding(
        padding: EdgeInsets.all(16.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'CONNECTION STATUS',
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 11.sp,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                    color: context.appColors.mutedText,
                  ),
                ),
                const Spacer(),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Refresh status',
                  onPressed: () => ref.invalidate(whatsappStatusProvider),
                  icon: Icon(
                    Icons.sync,
                    size: 18.w,
                    color: context.appColors.primary,
                  ),
                ),
              ],
            ),
            SizedBox(height: 8.h),
            statusAsync.when(
              loading: () => Padding(
                padding: EdgeInsets.symmetric(vertical: 12.h),
                child: Row(
                  children: [
                    SizedBox(
                      width: 18.w,
                      height: 18.w,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: context.appColors.primary,
                      ),
                    ),
                    SizedBox(width: 12.w),
                    Text(
                      'Checking WhatsApp backend...',
                      style: GoogleFonts.inter(
                        fontSize: 13.sp,
                        color: context.appColors.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              error: (err, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _StatusBadge(
                    label: 'ERROR',
                    color: context.appColors.error,
                  ),
                  SizedBox(height: 8.h),
                  Text(
                    friendlyErrorMessage(err, tag: 'WhatsAppStatus'),
                    style: GoogleFonts.inter(
                      fontSize: 12.sp,
                      color: context.appColors.error,
                    ),
                  ),
                ],
              ),
              data: (status) {
                final badgeColor = _statusColor(status.status, status.connected);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _StatusBadge(
                          label: status.status.toUpperCase(),
                          color: badgeColor,
                        ),
                        if (status.linkedPhone != null &&
                            status.linkedPhone!.isNotEmpty) ...[
                          SizedBox(width: 10.w),
                          Expanded(
                            child: Text(
                              status.linkedPhone!,
                              style: GoogleFonts.jetBrainsMono(
                                fontSize: 13.sp,
                                fontWeight: FontWeight.w600,
                                color: context.appColors.onSurface,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (status.lastError != null &&
                        status.lastError!.isNotEmpty) ...[
                      SizedBox(height: 10.h),
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(10.w),
                        decoration: BoxDecoration(
                          color: context.appColors.error.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8.w),
                          border: Border.all(
                            color: context.appColors.error.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          'Last error: ${status.lastError}',
                          style: GoogleFonts.inter(
                            fontSize: 12.sp,
                            color: context.appColors.error,
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionsCard() {
    return Card(
      child: Padding(
        padding: EdgeInsets.all(16.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'ACTIONS',
              style: GoogleFonts.jetBrainsMono(
                fontSize: 11.sp,
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
                color: context.appColors.mutedText,
              ),
            ),
            SizedBox(height: 12.h),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: context.appColors.primary,
                foregroundColor: context.appColors.onPrimary,
                padding: EdgeInsets.symmetric(vertical: 12.h),
              ),
              onPressed: _isBusy ? null : _openWebQr,
              icon: Icon(Icons.qr_code_2, size: 20.w),
              label: Text(
                'Open Web QR',
                style: GoogleFonts.inter(fontWeight: FontWeight.w700),
              ),
            ),
            SizedBox(height: 10.h),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.appColors.onSurface,
                      side: BorderSide(color: context.appColors.outline),
                      padding: EdgeInsets.symmetric(vertical: 11.h),
                    ),
                    onPressed: _isBusy
                        ? null
                        : () => _runAction(
                              (s) => s.connect(),
                              actionKey: 'connect',
                              successMessage: 'Reconnect requested',
                            ),
                    icon: _activeAction == 'connect'
                        ? SizedBox(
                            width: 16.w,
                            height: 16.w,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: context.appColors.onSurface,
                            ),
                          )
                        : Icon(Icons.link, size: 18.w),
                    label: const Text('Reconnect'),
                  ),
                ),
                SizedBox(width: 10.w),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.appColors.error,
                      side: BorderSide(
                        color: context.appColors.error.withValues(alpha: 0.4),
                      ),
                      padding: EdgeInsets.symmetric(vertical: 11.h),
                    ),
                    onPressed: _isBusy
                        ? null
                        : () => _runAction(
                              (s) => s.disconnect(),
                              actionKey: 'disconnect',
                              successMessage: 'Disconnected WhatsApp session',
                            ),
                    icon: _activeAction == 'disconnect'
                        ? SizedBox(
                            width: 16.w,
                            height: 16.w,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: context.appColors.error,
                            ),
                          )
                        : Icon(Icons.link_off, size: 18.w),
                    label: const Text('Disconnect'),
                  ),
                ),
              ],
            ),
            SizedBox(height: 10.h),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: context.appColors.surfaceContainerHighest,
                foregroundColor: context.appColors.primary,
                padding: EdgeInsets.symmetric(vertical: 12.h),
              ),
              onPressed: _isBusy
                  ? null
                  : () => _runAction(
                        (s) => s.sendDueReminders(),
                        actionKey: 'send_reminders',
                        successMessage: 'Due reminders queued on backend',
                        refreshLogs: true,
                      ),
              icon: _activeAction == 'send_reminders'
                  ? SizedBox(
                      width: 16.w,
                      height: 16.w,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: context.appColors.primary,
                      ),
                    )
                  : Icon(Icons.send_rounded, size: 18.w),
              label: Text(
                'Send Due Reminders Now',
                style: GoogleFonts.inter(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogsHeader(AsyncValue<List<WhatsAppReminderLog>> logsAsync) {
    final count = logsAsync.valueOrNull?.length;
    return Row(
      children: [
        Text(
          'RECENT REMINDER LOGS',
          style: GoogleFonts.jetBrainsMono(
            fontSize: 11.sp,
            fontWeight: FontWeight.bold,
            letterSpacing: 1,
            color: context.appColors.mutedText,
          ),
        ),
        if (count != null) ...[
          SizedBox(width: 8.w),
          Text(
            '($count)',
            style: GoogleFonts.jetBrainsMono(
              fontSize: 11.sp,
              color: context.appColors.primary,
            ),
          ),
        ],
        const Spacer(),
        TextButton.icon(
          onPressed: () => ref.invalidate(whatsappLogsProvider),
          icon: Icon(Icons.refresh, size: 16.w, color: context.appColors.primary),
          label: Text(
            'Refresh',
            style: GoogleFonts.inter(fontSize: 12.sp, color: context.appColors.primary),
          ),
        ),
      ],
    );
  }

  Widget _buildLogsList(AsyncValue<List<WhatsAppReminderLog>> logsAsync) {
    return logsAsync.when(
      loading: () => Padding(
        padding: EdgeInsets.symmetric(vertical: 24.h),
        child: Center(
          child: CircularProgressIndicator(color: context.appColors.primary),
        ),
      ),
      error: (err, _) => Card(
        child: Padding(
          padding: EdgeInsets.all(16.w),
          child: Text(
            'Failed to load logs: ${friendlyErrorMessage(err, tag: 'WhatsAppLogs')}',
            style: GoogleFonts.inter(fontSize: 13.sp, color: context.appColors.error),
          ),
        ),
      ),
      data: (logs) {
        if (logs.isEmpty) {
          return Card(
            child: Padding(
              padding: EdgeInsets.all(20.w),
              child: Center(
                child: Text(
                  'No reminder logs yet.',
                  style: GoogleFonts.inter(
                    fontSize: 13.sp,
                    color: context.appColors.mutedText,
                  ),
                ),
              ),
            ),
          );
        }

        return Column(
          children: logs.map((log) => _buildLogTile(log)).toList(),
        );
      },
    );
  }

  Widget _buildLogTile(WhatsAppReminderLog log) {
    final isSuccess = log.status.toLowerCase() == 'sent' ||
        log.status.toLowerCase() == 'success';
    final statusColor =
        isSuccess ? context.appColors.success : context.appColors.error;

    return Card(
      margin: EdgeInsets.only(bottom: 8.h),
      child: ListTile(
        contentPadding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 6.h),
        leading: Icon(
          isSuccess ? Icons.check_circle_outline : Icons.error_outline,
          color: statusColor,
          size: 22.w,
        ),
        title: Text(
          log.memberName?.isNotEmpty == true
              ? log.memberName!
              : (log.phone ?? log.memberId ?? 'Unknown member'),
          style: GoogleFonts.inter(
            fontSize: 14.sp,
            fontWeight: FontWeight.w600,
            color: context.appColors.onSurface,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (log.phone != null && log.phone!.isNotEmpty)
              Text(
                log.phone!,
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 11.sp,
                  color: context.appColors.mutedText,
                ),
              ),
            if (log.error != null && log.error!.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(top: 2.h),
                child: Text(
                  log.error!,
                  style: GoogleFonts.inter(
                    fontSize: 11.sp,
                    color: context.appColors.error,
                  ),
                ),
              ),
          ],
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              log.status.toUpperCase(),
              style: GoogleFonts.jetBrainsMono(
                fontSize: 10.sp,
                fontWeight: FontWeight.bold,
                color: statusColor,
              ),
            ),
            if (log.sentAt != null) ...[
              SizedBox(height: 2.h),
              Text(
                _logDateFormat.format(log.sentAt!),
                style: GoogleFonts.inter(
                  fontSize: 10.sp,
                  color: context.appColors.mutedText,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Color _statusColor(String status, bool connected) {
    if (connected || status.toLowerCase() == 'connected') {
      return context.appColors.success;
    }
    switch (status.toLowerCase()) {
      case 'qr_ready':
        return context.appColors.warning;
      case 'connecting':
        return context.appColors.primary;
      default:
        return context.appColors.error;
    }
  }
}

class _StatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6.w),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: GoogleFonts.jetBrainsMono(
          fontSize: 11.sp,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }
}
