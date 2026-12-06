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
import '../closet/closet_controller.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const routeName = '/profile/settings';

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
    final user = session?.user;
    final isGuest = user?.isAnonymous == true;
    final email = isGuest ? 'Guest session' : (user?.email ?? 'Unknown');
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
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SETTINGS',
              style: GoogleFonts.spaceGrotesk(
                fontSize: 32,
                fontWeight: FontWeight.w900,
                color: AppTheme.ink,
                letterSpacing: -1.0,
              ),
            ),
            const SizedBox(height: 24),

            // Account Card
            _SettingsCard(
              children: [
                _SettingsRow(
                  icon: Icons.email_outlined,
                  title: 'EMAIL',
                  subtitle: email,
                ),
                const _SettingsDivider(),
                _SettingsRow(
                  icon: Icons.person_outline,
                  title: 'ACCOUNT TYPE',
                  subtitle: isGuest ? 'Guest (Anonymous)' : 'Registered User',
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Plan Card
            _SettingsCard(
              children: [
                _SettingsRow(
                  icon: Icons.workspace_premium_outlined,
                  title: 'PLAN',
                  subtitle:
                      '${quota.remaining} of ${quota.dailyLimit} AI suggestions left today',
                  trailing: Container(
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
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 40, top: 2, bottom: 2),
                  child: Text(
                    isGuest
                        ? 'Create an account to upgrade'
                        : isPro
                            ? 'Manage your subscription'
                            : 'Tap to see plans and upgrade',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      color: isPro
                          ? Colors.white.withValues(alpha: 0.85)
                          : AppTheme.ink.withValues(alpha: 0.6),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Closet Stats Card
            _SettingsCard(
              children: [
                _SettingsRow(
                  icon: Icons.checkroom_outlined,
                  title: 'CLOSET',
                  subtitle: itemCount == null ? 'Loading...' : '$itemCount items indexed',
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Wear History Card (Coming Soon)
            _SettingsCard(
              children: [
                _SettingsRow(
                  icon: Icons.history,
                  title: 'WEAR HISTORY',
                  subtitle: 'COMING SOON',
                ),
              ],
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
    );
  }
}

// ===== Helper Widgets =====

class _SettingsCard extends StatelessWidget {
  final List<Widget> children;

  const _SettingsCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppTheme.ink, width: 3),
        boxShadow: const [
          BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
        ],
      ),
      child: Column(children: children),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;

  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    // ignore: unused_element_parameter - future-proofing for potential trailing widget
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.ink, size: 24),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.ink,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: AppTheme.ink.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
          // ignore: use_null_aware_elements - collection-if is the correct pattern for conditional widget inclusion
          trailing ?? const SizedBox.shrink(),
        ],
      ),
    );
  }
}

class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      color: AppTheme.ink.withValues(alpha: 0.1),
      margin: const EdgeInsets.symmetric(horizontal: 16),
    );
  }
}