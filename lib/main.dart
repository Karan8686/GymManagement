import 'package:google_fonts/google_fonts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:provider/provider.dart' as legacy_provider;
import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:animations/animations.dart';
import 'firebase_options.dart';
import 'viewmodels/member_viewmodel.dart';
import 'services/network_service.dart';
import 'views/home_page.dart';
import 'views/login_page.dart';
import 'views/paginated_analytics_page.dart';
import 'views/inactive_members_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Initialize Supabase
  await Supabase.initialize(
    url: 'https://jwbvsvweyyslanamdkde.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imp3YnZzdndleXlzbGFuYW1ka2RlIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODQ3MjAwMjUsImV4cCI6MjEwMDI5NjAyNX0.qcGA66p-jU2oDXlF8tHY8n0dGYIrVwAnnnimqzsior4',
  );

  // Initialize Network Service
  await NetworkService().initialize();

  runApp(
    ProviderScope(
      child: ScreenUtilInit(
        // 👇 Design size: based on standard phone (360x690 is safe)
        designSize: const Size(360, 690),
        minTextAdapt: true, // Auto-adapt text to system scale
        splitScreenMode: true, // For tablets
        builder: (context, child) => const MyApp(),
      ),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final darkTextTheme = GoogleFonts.interTextTheme(ThemeData.dark().textTheme);
    
    return legacy_provider.MultiProvider(
      providers: [legacy_provider.ChangeNotifierProvider(create: (_) => MemberViewModel())],
      child: MaterialApp(
        title: 'Lions Gym',
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          colorScheme: ColorScheme.dark(
            primary: const Color(0xFFC3F400),
            onPrimary: const Color(0xFF161E00),
            primaryContainer: const Color(0xFFC3F400),
            onPrimaryContainer: const Color(0xFF161E00),
            surface: const Color(0xFF0A0A0A),
            onSurface: const Color(0xFFE5E2E1),
            surfaceContainer: const Color(0xFF1A1A1A),
            surfaceContainerLow: const Color(0xFF131313),
            surfaceContainerHighest: const Color(0xFF2A2A2A),
            outline: const Color(0xFF333333),
            outlineVariant: const Color(0xFF444933),
            error: const Color(0xFFFFA5A5),
          ),
          scaffoldBackgroundColor: const Color(0xFF0A0A0A),
          textTheme: darkTextTheme,
          pageTransitionsTheme: const PageTransitionsTheme(
            builders: {
              TargetPlatform.android: FadeThroughPageTransitionsBuilder(),
              TargetPlatform.iOS: FadeThroughPageTransitionsBuilder(),
              TargetPlatform.macOS: FadeThroughPageTransitionsBuilder(),
              TargetPlatform.windows: FadeThroughPageTransitionsBuilder(),
            },
          ),
          appBarTheme: AppBarTheme(
            centerTitle: false,
            elevation: 0,
            backgroundColor: const Color(0xFF0A0A0A),
            foregroundColor: const Color(0xFFC3F400),
            surfaceTintColor: Colors.transparent,
            titleTextStyle: GoogleFonts.anton(
              fontSize: 20.sp,
              letterSpacing: 1.5,
              color: const Color(0xFFC3F400),
            ),
          ),
          navigationBarTheme: NavigationBarThemeData(
            backgroundColor: const Color(0xFF131313),
            indicatorColor: const Color(0xFFC3F400).withValues(alpha: 0.15),
            labelTextStyle: WidgetStateProperty.resolveWith((states) {
              final style = GoogleFonts.jetBrainsMono(
                fontSize: 10.sp,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              );
              if (states.contains(WidgetState.selected)) {
                return style.copyWith(color: const Color(0xFFC3F400));
              }
              return style.copyWith(color: const Color(0xFF8E9379));
            }),
            iconTheme: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) {
                return const IconThemeData(color: Color(0xFFC3F400));
              }
              return const IconThemeData(color: Color(0xFF8E9379));
            }),
          ),
          cardTheme: CardThemeData(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8.w),
              side: const BorderSide(color: Colors.white10, width: 1),
            ),
            color: const Color(0xFF1A1A1A),
          ),
          chipTheme: ChipThemeData(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4.w),
              side: const BorderSide(color: Colors.white10, width: 1),
            ),
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
            backgroundColor: const Color(0xFF131313),
            selectedColor: const Color(0xFFC3F400).withValues(alpha: 0.15),
            disabledColor: Colors.transparent,
            secondarySelectedColor: const Color(0xFFC3F400).withValues(alpha: 0.15),
            labelStyle: GoogleFonts.jetBrainsMono(
              fontSize: 11.sp,
              fontWeight: FontWeight.bold,
              color: const Color(0xFFE5E2E1),
            ),
            secondaryLabelStyle: GoogleFonts.jetBrainsMono(
              fontSize: 11.sp,
              fontWeight: FontWeight.bold,
              color: const Color(0xFFC3F400),
            ),
          ),
          dialogTheme: DialogThemeData(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12.w),
              side: const BorderSide(color: Colors.white10, width: 1),
            ),
            backgroundColor: const Color(0xFF1A1A1A),
            surfaceTintColor: Colors.transparent,
            titleTextStyle: GoogleFonts.anton(
              fontSize: 20.sp,
              letterSpacing: 1,
              color: Colors.white,
            ),
            contentTextStyle: GoogleFonts.inter(
              fontSize: 14.sp,
              color: const Color(0xFFE5E2E1),
            ),
          ),
          floatingActionButtonTheme: FloatingActionButtonThemeData(
            backgroundColor: const Color(0xFFC3F400),
            foregroundColor: const Color(0xFF161E00),
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8.w),
            ),
          ),
        ),
        builder: (context, child) {
          // 👇 Ensure ScreenUtil is initialized for all routes
          ScreenUtil.ensureScreenSize();
          return MediaQuery(
            // 👇 Preserve system text scale (important for accessibility)
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
            child: child!,
          );
        },
        home: const AuthWrapper(),
        debugShowCheckedModeBanner: false,
      ),
    );
  }
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  StreamSubscription<AuthState>? _supabaseSubscription;
  StreamSubscription<User?>? _firebaseSubscription;
  bool _isLoading = true;
  bool _isAuthenticated = false;

  @override
  void initState() {
    super.initState();
    _checkAuth();
  }

  void _checkAuth() {
    // Check initial state synchronously
    final hasSupabase = Supabase.instance.client.auth.currentSession != null;
    final hasFirebase = FirebaseAuth.instance.currentUser != null;

    if (hasSupabase || hasFirebase) {
      setState(() {
        _isAuthenticated = true;
        _isLoading = false;
      });
    }

    // Listen to Supabase changes
    _supabaseSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      _updateAuthState();
    });

    // Listen to Firebase changes
    _firebaseSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      _updateAuthState();
    });
  }

  void _updateAuthState() {
    final hasSupabase = Supabase.instance.client.auth.currentSession != null;
    final hasFirebase = FirebaseAuth.instance.currentUser != null;

    if (mounted) {
      setState(() {
        _isAuthenticated = hasSupabase || hasFirebase;
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _supabaseSubscription?.cancel();
    _firebaseSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_isAuthenticated) {
      return const MainScaffold();
    }

    return const LoginPage();
  }
}

class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  int _selectedIndex = 0;
  late final PageController _pageController;

  static final List<Widget> _pages = <Widget>[
    const HomePage(),
    const PaginatedAnalyticsPage(),
    const InactiveMembersPage(),
  ];

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _selectedIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: PageView.custom(
        controller: _pageController,
        onPageChanged: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        childrenDelegate: SliverChildBuilderDelegate(
          (context, index) => _pages[index],
          childCount: _pages.length,
          findChildIndexCallback: (Key key) {
            if (key is ValueKey<int>) {
              return key.value;
            }
            return null;
          },
        ),
        physics: const BouncingScrollPhysics(),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          margin: EdgeInsets.fromLTRB(16.w, 0, 16.w, 8.h),
          decoration: BoxDecoration(
            color: const Color(0xFF131313),
            borderRadius: BorderRadius.circular(24.w),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
            border: Border.all(
              color: Colors.white.withOpacity(0.05),
              width: 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24.w),
            child: NavigationBar(
              selectedIndex: _selectedIndex,
              height: 65.h,
              elevation: 0,
              backgroundColor: Colors.transparent,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              onDestinationSelected: (index) {
                setState(() {
                  _selectedIndex = index;
                  _pageController.animateToPage(
                    index,
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.ease,
                  );
                });
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.warning_amber_outlined),
                  selectedIcon: Icon(Icons.warning_amber),
                  label: 'Expired',
                  tooltip: '',
                ),
                NavigationDestination(
                  icon: Icon(Icons.block_outlined),
                  selectedIcon: Icon(Icons.block),
                  label: 'Inactive',
                  tooltip: '',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
