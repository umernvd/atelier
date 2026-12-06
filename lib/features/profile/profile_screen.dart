import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers/ai_providers.dart';
import '../../core/services/ai_service.dart';
import '../../core/services/closet_cache_service.dart';
import '../../core/services/guest_closet_service.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/brutalist_button.dart';
import '../../core/widgets/refreshable_list_view.dart';
import '../closet/closet_controller.dart';
import '../settings/settings_screen.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      await Supabase.instance.client.auth.signOut();
      if (user != null) {
        await ClosetCacheService.clear(userId: user.id);
      }
      await GuestClosetService.clear();
      if (!context.mounted) return;
      ref.invalidate(closetControllerProvider);
      context.go('/onboarding');
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sign out failed. Please try again.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = Supabase.instance.client.auth.currentSession;
    final isGuest = isGuestUser(session?.user);
    final email = isGuest ? 'Guest session' : (session?.user.email ?? 'Unknown');
    final itemCount = ref.watch(
      closetControllerProvider.select(
        (async) => async.maybeWhen(
          data: (items) => items.length,
          orElse: () => null,
        ),
      ),
    );
    final quota = ref.watch(aiQuotaProvider).valueOrNull ?? AIQuota.fallback;
    final isPro = quota.isPro;

    return Scaffold(
      backgroundColor: AppTheme.canvas,
      body: RefreshableListView(
        onRefresh: () async => ref.invalidate(closetControllerProvider),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PROFILE',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.ink,
                  letterSpacing: -1.0,
                ),
              ),
              const SizedBox(height: 24),

              // Account Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: AppTheme.ink, width: 3),
                  boxShadow: const [
                    BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ACCOUNT',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.ink.withValues(alpha: 0.6),
                        letterSpacing: 1.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      email,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isGuest ? AppTheme.secondary : AppTheme.primary,
                        border: Border.all(color: AppTheme.ink, width: 2),
                      ),
                      child: Text(
                        isGuest ? 'GUEST' : 'MEMBER',
                        style: GoogleFonts.spaceGrotesk(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Plan Card
              GestureDetector(
                onTap: isGuest ? null : () => context.push('/profile/pro'),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: isPro ? AppTheme.primary : Colors.white,
                    border: Border.all(color: AppTheme.ink, width: 3),
                    boxShadow: const [
                      BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'PLAN',
                            style: GoogleFonts.spaceGrotesk(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: isPro
                                  ? Colors.white.withValues(alpha: 0.8)
                                  : AppTheme.ink.withValues(alpha: 0.6),
                              letterSpacing: 1.5,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isPro ? Colors.white : AppTheme.canvas,
                              border: Border.all(color: AppTheme.ink, width: 2),
                            ),
                            child: Text(
                              isPro ? 'PRO' : 'FREE',
                              style: GoogleFonts.spaceGrotesk(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.ink,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${quota.remaining} of ${quota.dailyLimit} AI '
                        'suggestions left today',
                        style: GoogleFonts.spaceGrotesk(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: isPro ? Colors.white : AppTheme.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isGuest
                            ? 'Create an account to upgrade'
                            : isPro
                                ? 'Manage your subscription'
                                : 'Tap to see plans and upgrade',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: isPro
                              ? Colors.white.withValues(alpha: 0.85)
                              : AppTheme.ink.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Closet Stats Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: AppTheme.ink, width: 3),
                  boxShadow: const [
                    BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CLOSET',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.ink.withValues(alpha: 0.6),
                        letterSpacing: 1.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      itemCount == null ? 'Loading...' : '$itemCount items indexed',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.ink,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Settings Card (NEW)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: AppTheme.ink, width: 3),
                  boxShadow: const [
                    BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SETTINGS',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.ink.withValues(alpha: 0.6),
                        letterSpacing: 1.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    BrutalistButton(
                      text: 'OPEN SETTINGS',
                      backgroundColor: AppTheme.primary,
                      textColor: Colors.white,
                      icon: Icons.settings,
                      onPressed: () => context.push(SettingsScreen.routeName),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Wear History Card (Coming Soon)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: AppTheme.ink, width: 3),
                  boxShadow: const [
                    BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'WEAR HISTORY',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.ink.withValues(alpha: 0.6),
                        letterSpacing: 1.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Icon(
                          Icons.history,
                          color: AppTheme.ink.withValues(alpha: 0.4),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'COMING SOON',
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.ink.withValues(alpha: 0.4),
                            letterSpacing: 1.0,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // Sign Out Button
              BrutalistButton(
                text: 'SIGN OUT',
                backgroundColor: AppTheme.secondary,
                textColor: Colors.white,
                icon: Icons.logout,
                onPressed: () => _signOut(context, ref),
              ),
            ],
          ),
        ),
      ),
    );
  }
}