import 'package:go_router/go_router.dart';

import '../screens/attendance/attendance_sheet_screen.dart';
import '../screens/auth/blocked_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/register_screen.dart';
import '../screens/home/home_screen.dart';
import '../screens/profile/profile_screen.dart';
import '../screens/setup/setup_required_screen.dart';
import '../screens/splash/splash_screen.dart';

final GoRouter appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (context, state) => const SplashScreen()),
    GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
    GoRoute(
      path: '/register',
      builder: (context, state) => const RegisterScreen(),
    ),
    GoRoute(
      path: '/blocked',
      builder: (context, state) => const BlockedScreen(),
    ),
    GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
    GoRoute(
      path: '/attendance',
      builder: (context, state) => AttendanceSheetScreen(
        launchGate: state.uri.queryParameters['mode'] == 'launch',
        requestMode: state.uri.queryParameters['mode'] == 'request',
      ),
    ),
    GoRoute(
      path: '/profile',
      builder: (context, state) => const ProfileScreen(),
    ),
    GoRoute(
      path: '/setup',
      builder: (context, state) => const SetupRequiredScreen(),
    ),
  ],
);
