import 'package:intl/intl.dart';

/// Pure utilities for formatting payment reminder messages and normalizing
/// phone numbers for WhatsApp / SMS sharing.
abstract final class SharingUtils {
  static final DateFormat _dateFormatter = DateFormat('M/d/yyyy');
  static final RegExp _nonDigitRegex = RegExp(r'[^\d]');

  static String buildReminderMessage({
    required String memberName,
    DateTime? expiryDate,
  }) {
    final dueDate = expiryDate ?? DateTime.now();
    return '''Hi *$memberName*,
This is reminder that your Gym Membership Fee Is Due On, ${_dateFormatter.format(dueDate)}
Please Make your Payment online using the QR code or at the front desk to avoid any Interruption
In your Membership 

In Case you have already paid the fee than please Inform To the Front desk  
or If you are not coming to the gym than reply on this message 

Thank You 
LIONS GYM''';
  }

  static String? normalizePhone(String contact) {
    var digits = contact.replaceAll(_nonDigitRegex, '');
    if (digits.startsWith('00')) {
      digits = digits.substring(2);
    }
    if (digits.length == 11 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }
    if (digits.length < 10 || digits.length > 15) return null;
    return digits.length == 10 ? '91$digits' : digits;
  }
}
