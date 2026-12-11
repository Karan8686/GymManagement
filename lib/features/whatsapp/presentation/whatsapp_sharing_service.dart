import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/utils/sharing_utils.dart';
import '../../../utils/logger.dart';
import '../../members/domain/member.dart';
import '../data/whatsapp_backend_service.dart';
import 'providers/whatsapp_providers.dart';

/// Provider for [WhatsAppSharingService].
final whatsAppSharingServiceProvider = Provider<WhatsAppSharingService>((ref) {
  return WhatsAppSharingService(ref);
});

/// Riverpod-aware service for sending WhatsApp (Baileys auto-send or direct
/// `wa.me` fallback) and SMS membership payment reminders.
class WhatsAppSharingService {
  WhatsAppSharingService(this._ref);

  final Ref _ref;

  Future<void> sendWhatsApp(
    BuildContext context,
    Member member, {
    WhatsAppBackendService? backendService,
    VoidCallback? onAutoSendSuccess,
  }) async {
    final phone = SharingUtils.normalizePhone(member.contactNumber);
    if (phone == null) {
      _showSnackBar(context, 'Invalid phone number', isError: true);
      return;
    }

    final message = SharingUtils.buildReminderMessage(
      memberName: member.name,
      expiryDate: member.membershipExpiryDate,
    );

    try {
      final bool useBaileys =
          _ref.read(baileysAutoSendProvider).valueOrNull ??
              await _ref.read(baileysAutoSendProvider.future);
      if (useBaileys && member.id.isNotEmpty) {
        final WhatsAppBackendService service =
            backendService ?? _ref.read(whatsappBackendServiceProvider);
        final result = await service.sendToMember(
          memberId: member.id,
          phone: phone,
          message: message,
        );
        if (result.ok) {
          if (context.mounted) {
            onAutoSendSuccess?.call();
          }
          await Fluttertoast.showToast(
            msg: 'WhatsApp reminder sent to ${member.name}',
            gravity: ToastGravity.BOTTOM,
            backgroundColor: Colors.green,
            textColor: Colors.white,
          );
          return;
        }
        Logger.w(
          'WhatsAppSharingService',
          'Baileys auto-send failed (${result.statusCode}): ${result.error}',
        );
        await Fluttertoast.showToast(
          msg: 'Auto-send unavailable, opening WhatsApp',
          gravity: ToastGravity.BOTTOM,
          backgroundColor: Colors.orange,
          textColor: Colors.white,
        );
      }
    } catch (e) {
      Logger.w(
        'WhatsAppSharingService',
        'Baileys auto-send error, falling back to direct WhatsApp',
        e,
      );
      await Fluttertoast.showToast(
        msg: 'Auto-send unavailable, opening WhatsApp',
        gravity: ToastGravity.BOTTOM,
        backgroundColor: Colors.orange,
        textColor: Colors.white,
      );
    }

    await Clipboard.setData(ClipboardData(text: message));

    if (!context.mounted) return;
    try {
      await _launchWhatsAppUrl(context, phone, message);
    } catch (e) {
      Logger.e('WhatsAppSharingService', 'Error opening WhatsApp', e);
      if (context.mounted) {
        _showSnackBar(context, 'Could not open WhatsApp', isError: true);
      }
    }
  }

  Future<void> _launchWhatsAppUrl(
    BuildContext context,
    String phone,
    String message,
  ) async {
    final encodedMessage = Uri.encodeComponent(message);
    final url = Uri.parse('https://wa.me/$phone?text=$encodedMessage');
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
      return;
    }

    final simpleUrl = Uri.parse('https://wa.me/$phone');
    if (await canLaunchUrl(simpleUrl)) {
      await launchUrl(simpleUrl, mode: LaunchMode.externalApplication);
      return;
    }

    if (context.mounted) {
      _showSnackBar(context, 'Could not open WhatsApp', isError: true);
    }
  }

  Future<void> sendSms(BuildContext context, Member member) async {
    final phone = SharingUtils.normalizePhone(member.contactNumber);
    if (phone == null) {
      _showSnackBar(context, 'Invalid phone number', isError: true);
      return;
    }

    final message = SharingUtils.buildReminderMessage(
      memberName: member.name,
      expiryDate: member.membershipExpiryDate,
    );
    final smsUri = Uri(
      scheme: 'sms',
      path: phone,
      queryParameters: {'body': message},
    );

    try {
      if (await canLaunchUrl(smsUri)) {
        final launched = await launchUrl(smsUri);
        if (!launched && context.mounted) {
          _showSnackBar(context, 'Could not open SMS app', isError: true);
        }
      } else if (context.mounted) {
        _showSnackBar(context, 'SMS app not found', isError: true);
      }
    } catch (e) {
      Logger.e('WhatsAppSharingService', 'Error opening SMS app', e);
      if (context.mounted) {
        _showSnackBar(context, 'Could not open SMS app', isError: true);
      }
    }
  }

  void _showSnackBar(
    BuildContext context,
    String message, {
    bool isError = false,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }
}
