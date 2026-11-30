import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData, rootBundle;
import 'package:fluttertoast/fluttertoast.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../features/members/domain/member.dart';
import '../../utils/logger.dart';

/// Utilities for sharing membership payment reminders and QR codes via WhatsApp / SMS.
abstract final class SharingUtils {
  static final DateFormat _dateFormatter = DateFormat('M/d/yyyy');
  static const String _qrAssetPath = 'assets/payment_qr.jpg';

  static String buildReminderMessage(Member member) {
    final dueDate = member.membershipExpiryDate ?? DateTime.now();
    return '''Hi *${member.name}*,
This is reminder that your Gym Membership Fee Is Due On, ${_dateFormatter.format(dueDate)}
Please Make your Payment online using the QR code or at the front desk to avoid any Interruption
In your Membership 

In Case you have already paid the fee than please Inform To the Front desk  
or If you are not coming to the gym than reply on this message 

Thank You 
LIONS GYM''';
  }

  static String? _normalizePhone(String contact) {
    final digits = contact.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.isEmpty) return null;
    return digits.length == 10 ? '91$digits' : digits;
  }

  static Future<File?> _loadPaymentQrToTempFile() async {
    try {
      final byteData = await rootBundle.load(_qrAssetPath);
      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/lions_gym_payment_qr.jpg');
      await file.writeAsBytes(
        byteData.buffer.asUint8List(
          byteData.offsetInBytes,
          byteData.lengthInBytes,
        ),
        flush: true,
      );
      return file;
    } catch (e) {
      Logger.w('SharingUtils', 'Failed to load payment QR asset', e);
      return null;
    }
  }

  static Future<void> sendWhatsApp(BuildContext context, Member member) async {
    final phone = _normalizePhone(member.contactNumber);
    if (phone == null) {
      _showSnackBar(context, 'Invalid phone number', isError: true);
      return;
    }

    final message = buildReminderMessage(member);
    await Clipboard.setData(ClipboardData(text: message));

    try {
      final qrFile = await _loadPaymentQrToTempFile();
      if (qrFile != null && await qrFile.exists()) {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(qrFile.path)],
            text: message,
            subject: 'LIONS GYM Payment Reminder',
          ),
        );
      } else if (context.mounted) {
        await _launchWhatsAppUrl(context, phone, message);
      }

      Fluttertoast.showToast(
        msg: 'WhatsApp message sent to ${member.name}',
        gravity: ToastGravity.BOTTOM,
        backgroundColor: Colors.green,
        textColor: Colors.white,
      );
    } catch (e) {
      Logger.e('SharingUtils', 'Error sending WhatsApp', e);
      if (context.mounted) {
        await _launchWhatsAppUrl(context, phone, message);
      }
    }
  }

  static Future<void> _launchWhatsAppUrl(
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

  static Future<void> sendSms(BuildContext context, Member member) async {
    final phone = _normalizePhone(member.contactNumber);
    if (phone == null) {
      _showSnackBar(context, 'Invalid phone number', isError: true);
      return;
    }

    final message = buildReminderMessage(member);
    final smsUri = Uri(
      scheme: 'sms',
      path: phone,
      queryParameters: {'body': message},
    );

    if (await canLaunchUrl(smsUri)) {
      await launchUrl(smsUri);
    } else if (context.mounted) {
      _showSnackBar(context, 'SMS app not found', isError: true);
    }
  }

  static void _showSnackBar(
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
