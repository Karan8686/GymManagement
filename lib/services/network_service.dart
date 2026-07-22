import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;

class NetworkService {
  static final NetworkService _instance = NetworkService._internal();
  final Connectivity _connectivity = Connectivity();
  bool _isConnected = true;

  NetworkService._internal();

  factory NetworkService() => _instance;

  /// Initialize network status on app start
  Future<void> initialize() async {
    try {
      final result = await _connectivity.checkConnectivity();
      _isConnected = result != ConnectivityResult.none;
    } catch (e) {
      // On error, assume offline to prevent silent failures
      _isConnected = false;
      _logError('Error initializing NetworkService', e);
    }
  }

  /// Check if device has network connectivity (Wi-Fi/mobile)
  Future<bool> checkConnection() async {
    try {
      final result = await _connectivity.checkConnectivity();
      _isConnected = result != ConnectivityResult.none;
      return _isConnected;
    } catch (e) {
      // Preserve last known state (or assume offline)
      _logError('Error checking connectivity', e);
      return _isConnected; // or `return false` for stricter offline fallback
    }
  }

  /// Check if internet is actually reachable (e.g., not just Wi-Fi without internet)
  Future<bool> checkInternetReachability({Duration timeout = const Duration(seconds: 5)}) async {
  try {
    final response = await http.head(
      Uri.parse('https://www.google.com/generate_204'),
    ).timeout(timeout); // ✅ Correct: applied to Future

    return response.statusCode == 204;
  } on SocketException {
    return false;
  } on TimeoutException {
    return false;
  } catch (e) {
    _logError('Error checking internet reachability', e);
    return false;
  }
}

  /// Current connectivity status (based on last known network state)
  bool get isConnected => _isConnected;

  /// Stream of connectivity changes (true = connected, false = offline)
  Stream<bool> get connectionStatus {
    // Avoid caching stream; let consumer manage subscription
    return _connectivity.onConnectivityChanged
        .map((result) => result != ConnectivityResult.none);
  }

  void _logError(String message, Object error) {
    // Use your Logger if available, e.g., Logger.e('Network', message, error);
    print('$message: $error');
  }
}