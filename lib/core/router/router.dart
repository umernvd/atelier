import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/theme.dart';
import '../utils/app_logger.dart';
import '../widgets/app_drawer.dart';
import '../widgets/atelier_header.dart';
import '../../features/capture/capture_screen.dart';
import '../../features/closet/closet_screen.dart';
import '../../features/auth/sign_in_screen.dart';
import '../../features/auth/sign_up_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/onboarding/profile_setup_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/profile/profile_edit_screen.dart';
import '../../features/profile/pro_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/style_me/style_me_screen.dart';

class AppNavigationShell extends StatefulWidget {
  final StatefulNavigationShell navigationShell;

  const AppNavigationShell({super.key, required this.navigationShell});

  @override
  State<AppNavigationShell> createState() => _AppNavigationShellState();
}

class _AppNavigationShellState extends State<AppNavigationShell> {
  // The key must outlive builds. Creating it in `build` gives the Scaffold a
  // new identity on every rebuild, which unmounts and re-inflates the whole
  // tab subtree mid-frame: the camera preview restarts, a focused TextField
  // loses its input connection, and overlay layout can be re-entered
  // (`!_debugDoingThisLayout`).
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  Widget build(BuildContext context) {
    final navigationShell = widget.navigationShell;
    final kbOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Scaffold(
      key: _scaffoldKey,
      // Shell owns the top bar for all tab branches.
      // Branch root screens should not set their own `appBar`.
      appBar: AtelierHeader(
        onMenuPressed: () => _scaffoldKey.currentState?.openDrawer(),
      ),
      drawer: const AppDrawer(),
      body: navigationShell,
      bottomNavigationBar: kbOpen
          ? null
          : Container(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppTheme.ink, width: 3)),
              ),
              padding: const EdgeInsets.only(top: 6),
              child: Theme(
                data: Theme.of(context).copyWith(
                  splashFactory: NoSplash.splashFactory,
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                ),
                child: BottomNavigationBar(
                  backgroundColor: AppTheme.canvas,
                  type: BottomNavigationBarType.fixed,
                  selectedItemColor: AppTheme.primary,
                  unselectedItemColor: AppTheme.ink,
                  showSelectedLabels: true,
                  showUnselectedLabels: true,
                  selectedLabelStyle: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                  currentIndex: navigationShell.currentIndex,
                  onTap: (index) {
                    navigationShell.goBranch(
                      index,
                      initialLocation: index == navigationShell.currentIndex,
                    );
                  },
                  items: const [
                    BottomNavigationBarItem(
                      icon: Icon(Icons.checkroom),
                      label: 'Closet',
                    ),
                    BottomNavigationBarItem(
                      icon: Icon(Icons.camera_alt),
                      label: 'Capture',
                    ),
                    BottomNavigationBarItem(
                      icon: Icon(Icons.auto_awesome),
                      label: 'Style Me',
                    ),
                    BottomNavigationBarItem(
                      icon: Icon(Icons.person),
                      label: 'Profile',
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

final GoRouter appRouter = GoRouter(
  initialLocation: '/onboarding',
  refreshListenable: GoRouterRefreshStream(
    Supabase.instance.client.auth.onAuthStateChange,
  ),
  redirect: (context, state) {
    final session = Supabase.instance.client.auth.currentSession;
    final location = state.matchedLocation;
    final isAuthRoute = location == '/onboarding' ||
        location == '/auth/sign-in' ||
        location == '/auth/sign-up';
    final isProfileSetup = location == '/profile-setup';

    if (session == null) {
      return isAuthRoute ? null : '/onboarding';
    }
    if (isAuthRoute) return '/closet';
    // If authenticated but on profile-setup, allow it (screen will redirect if complete)
    if (isProfileSetup) return null;
    return null;
  },
  routes: [
    GoRoute(
      path: '/onboarding',
      builder: (context, state) => const OnboardingScreen(),
    ),
    GoRoute(
      path: '/auth/sign-in',
      builder: (context, state) => const SignInScreen(),
    ),
    GoRoute(
      path: '/auth/sign-up',
      builder: (context, state) => const SignUpScreen(),
    ),
    GoRoute(
      path: '/profile-setup',
      builder: (context, state) => const ProfileSetupScreen(),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return AppNavigationShell(navigationShell: navigationShell);
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/closet',
              builder: (context, state) => const ClosetScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/capture',
              builder: (context, state) => const CaptureScreen(),
              routes: [
                GoRoute(
                  path: 'result',
                  builder: (context, state) => const CaptureResultScreen(),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/style-me',
              builder: (context, state) => const StyleMeScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/profile',
              builder: (context, state) => const ProfileScreen(),
              routes: [
                GoRoute(
                  path: 'pro',
                  builder: (context, state) => const ProScreen(),
                ),
                GoRoute(
                  path: 'settings',
                  builder: (context, state) => const SettingsScreen(),
                ),
                GoRoute(
                  path: 'edit-profile',
                  builder: (context, state) => const ProfileEditScreen(),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  ],
);

class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    _subscription = stream.asBroadcastStream().listen(
      (_) {
        notifyListeners();
      },
      // Token-refresh failures (offline / connection reset) arrive as stream
      // errors. Handle them, or they become uncaught async exceptions and no
      // listener gets `notifyListeners()`.
      onError: (Object error, StackTrace stack) {
        AppLogger.warn('router', 'auth stream error; keeping route', error);
      },
    );
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
