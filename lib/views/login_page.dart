import 'package:flutter/material.dart';
import '../core/supabase/supabase_auth_service.dart';
import '../services/firebase_service.dart';
import '../services/network_service.dart';
import 'home_page.dart';
import 'no_network_screen.dart';
import '../utils/logger.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool _isLoading = false;
  String? _error;
  final NetworkService networkService = NetworkService();
  bool _isNetworkConnected = true;

  @override
  void initState() {
    super.initState();
    _checkNetworkStatus();
    _listenToNetworkChanges();
  }

  void _checkNetworkStatus() async {
    Logger.d('Network', 'Checking network status in LoginPage');
    final isConnected = await networkService.checkConnection();
    if (mounted) {
      setState(() {
        _isNetworkConnected = isConnected;
      });
      Logger.d(
        'Network',
        'LoginPage network status set to: $_isNetworkConnected',
      );
    }
  }

  void _listenToNetworkChanges() {
    Logger.d('Network', 'Setting up network listener in LoginPage');
    networkService.connectionStatus.listen((isConnected) {
      Logger.d('Network', 'LoginPage received network status: $isConnected');
      if (mounted) {
        setState(() {
          _isNetworkConnected = isConnected;
        });
        print(
          'DEBUG: LoginPage network status updated to: $_isNetworkConnected',
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_isNetworkConnected) {
      return NoNetworkScreen(
        onRetry: () {
          _checkNetworkStatus();
        },
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 40),

                // App Logo
                Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.grey[300]!, width: 2),
                  ),
                  child: ClipOval(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Icon(
                        Icons.fitness_center_rounded,
                        size: 80,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 32),

                // App Title
                const Text(
                  'Lions Gyms',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                    letterSpacing: 0.5,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),

                // App Description
                Text(
                  'Manage gym memberships and fees\nwith cloud sync',
                  style: TextStyle(
                    fontSize: 15,
                    color: Colors.grey[600],
                    height: 1.5,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 48),

                // Error Message
                if (_error != null) ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.red[50],
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.red[200]!),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline,
                          color: Colors.red[700],
                          size: 20,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _error!,
                            style: TextStyle(
                              color: Colors.red[700],
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],

                // Google Sign-In Button
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: _isLoading ? null : _signInWithGoogle,
                    icon: _isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white,
                              ),
                            ),
                          )
                        : const Icon(Icons.login, size: 20),
                    label: Text(
                      _isLoading ? 'Signing in...' : 'Continue with Google',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black87,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      disabledBackgroundColor: Colors.grey[400],
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 48),

                // Features List
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.grey[50],
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey[200]!),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Features',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey[700],
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 20),
                      _buildFeatureItem(
                        Icons.upload_file_outlined,
                        'Upload Excel Files',
                        'Import member data from .xlsx files',
                      ),
                      const SizedBox(height: 16),
                      _buildFeatureItem(
                        Icons.search,
                        'Search & Filter',
                        'Find members by name, phone, or plan',
                      ),
                      const SizedBox(height: 16),
                      _buildFeatureItem(
                        Icons.edit_outlined,
                        'Manage Members',
                        'Add, edit, or renew memberships',
                      ),
                      const SizedBox(height: 16),
                      _buildFeatureItem(
                        Icons.cloud_sync_outlined,
                        'Cloud Sync',
                        'Your data is automatically backed up',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 40),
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
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.grey[200],
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: Colors.black87, size: 20),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.black87,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: TextStyle(
                  color: Colors.grey[600],
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _signInWithGoogle() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final supabaseAuth = SupabaseAuthService();
      try {
        final authResponse = await supabaseAuth.signInWithGoogle();
        if (authResponse.user != null) {
          if (mounted) {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (context) => const HomePage()),
            );
          }
          return;
        }
      } catch (supabaseError) {
        Logger.w('Login', 'Supabase Auth fallthrough to Firebase: $supabaseError');
        // Fallback to Firebase Auth
        final firebaseService = FirebaseService();
        final userCredential = await firebaseService.signInWithGoogle();
        if (userCredential.user != null) {
          if (mounted) {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (context) => const HomePage()),
            );
          }
          return;
        }
      }
    } catch (e) {
      setState(() {
        _error = 'Error signing in: ${e.toString()}';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }
}
