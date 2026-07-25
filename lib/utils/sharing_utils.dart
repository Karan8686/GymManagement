import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:share_plus/share_plus.dart';
import '../models/member.dart';

class SharingUtils {
  static final DateFormat _dateFormatter = DateFormat('M/d/yyyy');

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

  static Future<void> sendWhatsApp(BuildContext context, Member member) async {
    final phone = _normalizePhone(member.contactNumber);
    if (phone == null) {
      _showSnackBar(context, "Invalid phone number", isError: true);
      return;
    }

    final message = buildReminderMessage(member);
    await Clipboard.setData(ClipboardData(text: message));

    try {
      final qrFile = File('d:/StudentH-main/assets/Payment Qr.jpg');
      if (await qrFile.exists()) {
        await Share.shareXFiles(
          [XFile(qrFile.path)],
          text: message,
          subject: 'LIONS GYM Payment Reminder',
        );
      } else {
        final encodedMessage = Uri.encodeComponent(message);
        final url = Uri.parse('https://wa.me/$phone?text=$encodedMessage');
        if (await canLaunchUrl(url)) {
          await launchUrl(url, mode: LaunchMode.externalApplication);
        } else {
          final simpleUrl = Uri.parse('https://wa.me/$phone');
          if (await canLaunchUrl(simpleUrl)) {
            await launchUrl(simpleUrl);
          } else {
            _showSnackBar(context, "Could not open WhatsApp", isError: true);
          }
        }
      }

      Fluttertoast.showToast(
        msg: "💬 WhatsApp message sent to ${member.name}",
        gravity: ToastGravity.BOTTOM,
        backgroundColor: Colors.green,
        textColor: Colors.white,
      );
    } catch (e) {
      debugPrint("Error sending WhatsApp: $e");
      final encodedMessage = Uri.encodeComponent(message);
      final url = Uri.parse('https://wa.me/$phone?text=$encodedMessage');
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      } else {
        _showSnackBar(context, "Could not open WhatsApp", isError: true);
      }
    }
  }

  static Future<void> sendSms(BuildContext context, Member member) async {
    final phone = _normalizePhone(member.contactNumber);
    if (phone == null) {
      _showSnackBar(context, "Invalid phone number", isError: true);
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
    } else {
      _showSnackBar(context, "SMS app not found", isError: true);
    }
  }

  static void _showSnackBar(BuildContext context, String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }
}
