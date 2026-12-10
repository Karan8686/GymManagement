import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/whatsapp/data/whatsapp_backend_service.dart';
import '../../utils/logger.dart';

/// Maps raw exceptions to user-friendly error messages while logging the
/// underlying details via [Logger.e].
String friendlyErrorMessage(
  Object error, {
  String tag = 'AppError',
  String fallback = 'Something went wrong. Please try again.',
}) {
  Logger.e(tag, 'Error surfaced to UI', error);

  if (error is SocketException) {
    return 'Unable to connect. Please check your internet connection.';
  }
  if (error is TimeoutException) {
    return 'The request timed out. Please try again.';
  }
  if (error is AuthException) {
    return error.message.isNotEmpty
        ? error.message
        : 'Authentication failed. Please sign in again.';
  }
  if (error is PostgrestException) {
    return error.message.isNotEmpty
        ? error.message
        : 'Database request failed. Please try again.';
  }
  if (error is WhatsAppBackendException) {
    return error.message.isNotEmpty
        ? error.message
        : 'WhatsApp service is currently unavailable.';
  }

  final raw = error.toString();
  final lower = raw.toLowerCase();
  if (lower.contains('socketexception') ||
      lower.contains('failed host lookup') ||
      lower.contains('network is unreachable') ||
      lower.contains('connection refused')) {
    return 'Unable to connect. Please check your internet connection.';
  }
  if (lower.contains('timeoutexception') || lower.contains('timed out')) {
    return 'The request timed out. Please try again.';
  }

  final stripped = raw.replaceFirst(RegExp(r'^Exception:\s*'), '').trim();
  if (stripped.isEmpty || stripped == 'null') {
    return fallback;
  }
  return stripped;
}
