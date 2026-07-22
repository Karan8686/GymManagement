import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:provider/provider.dart' as legacy_provider;
import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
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
    return legacy_provider.MultiProvider(
      providers: [legacy_provider.ChangeNotifierProvider(create: (_) => MemberViewModel())],
      child: MaterialApp(
        title: 'Lions Gym',
        builder: (context, child) {
          // 👇 Ensure ScreenUtil is initialized for all routes
          ScreenUtil.ensureScreenSize();
          return MediaQuery(
            // 👇 Preserve system text scale (important for accessibility)
            data: MediaQuery.of(context).copyWith(textScaleFactor: 1.0),
            child: child!,
          );
        },
        home: const AuthWrapper(),
        debugShowCheckedModeBanner: false,
      ),
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasData && snapshot.data != null) {
          return const MainScaffold();
        }
        return const LoginPage();
      },
    );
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
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: Colors.grey[300]!, width: 1)),
        ),
        child: BottomNavigationBar(
          currentIndex: _selectedIndex,
          selectedItemColor: Colors.black87,
          unselectedItemColor: Colors.grey[400],
          backgroundColor: Colors.white,
          elevation: 0,
          type: BottomNavigationBarType.fixed,
          selectedFontSize: 12.sp, // 👈 Scale font
          unselectedFontSize: 12.sp, // 👈 Scale font
          selectedLabelStyle: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 12.sp,
          ),
          onTap: (index) {
            setState(() {
              _selectedIndex = index;
              _pageController.animateToPage(
                index,
                duration: const Duration(milliseconds: 350),
                curve: Curves.ease,
              );
            });
          },
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              activeIcon: Icon(Icons.home),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.warning_amber_outlined),
              activeIcon: Icon(Icons.warning_amber),
              label: 'Expired',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.block_outlined),
              activeIcon: Icon(Icons.block),
              label: 'Inactive',
            ),
          ],
        ),
      ),
    );
  }
}
