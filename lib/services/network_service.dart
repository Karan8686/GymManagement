import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../utils/logger.dart';

final networkServiceProvider = Provider<NetworkService>((ref) {
  return NetworkService();
});

final connectivityStreamProvider = StreamProvider<bool>((ref) {
  return ref.watch(networkServiceProvider).connectionStatus;
});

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
      _logError('Error checking connectivity', e);
      return _isConnected;
    }
  }

  /// Current connectivity status (based on last known network state)
  bool get isConnected => _isConnected;

  /// Stream of connectivity changes (true = connected, false = offline)
  Stream<bool> get connectionStatus {
    return _connectivity.onConnectivityChanged
        .map((result) => result != ConnectivityResult.none);
  }

  void _logError(String message, Object error) {
    Logger.e('Network', message, error);
  }
}
