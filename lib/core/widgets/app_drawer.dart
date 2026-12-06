import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/theme.dart';
import '../widgets/brutalist_button.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: AppTheme.canvas,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'MENU',
                style: GoogleFonts.spaceGrotesk(
                  fontWeight: FontWeight.w900,
                  fontSize: 24,
                  color: AppTheme.ink,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            _DrawerItem(
              icon: Icons.edit_outlined,
              label: 'EDIT PROFILE',
              onTap: () {
                Navigator.of(context).pop();
                context.go('/profile/edit-profile');
              },
            ),
            _DrawerItem(
              icon: Icons.content_cut_outlined,
              label: 'GROOMING PROFILE',
              onTap: () {
                Navigator.of(context).pop();
                // Placeholder for future grooming features
              },
            ),
            _DrawerItem(
              icon: Icons.info_outline,
              label: 'ABOUT',
              onTap: () {
                Navigator.of(context).pop();
                // TODO: Navigate to about screen
              },
            ),
            const Spacer(),
            _DrawerItem(
              icon: Icons.logout,
              label: 'SIGN OUT',
              isDestructive: true,
              onTap: () {
                Navigator.of(context).pop();
                _signOut(context);
              },
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  void _signOut(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.canvas,
        shape: const RoundedRectangleBorder(
          side: BorderSide(color: AppTheme.ink, width: 3),
          borderRadius: BorderRadius.zero,
        ),
        title: Text(
          'SIGN OUT',
          style: GoogleFonts.spaceGrotesk(
            color: AppTheme.ink,
            fontWeight: FontWeight.bold,
            fontSize: 18,
            letterSpacing: 1.2,
          ),
        ),
        content: Text(
          'Are you sure you want to sign out?',
          style: GoogleFonts.plusJakartaSans(
            color: AppTheme.ink,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'CANCEL',
              style: GoogleFonts.spaceGrotesk(
                color: AppTheme.ink,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          BrutalistButton(
            text: 'SIGN OUT',
            backgroundColor: Colors.red.shade700,
            textColor: Colors.white,
            onPressed: () async {
              Navigator.of(ctx).pop();
              await _performSignOut(context);
            },
          ),
        ],
        actionsPadding: const EdgeInsets.all(16),
      ),
    );
  }

  Future<void> _performSignOut(BuildContext context) async {
    final auth = Supabase.instance.client.auth;
    await auth.signOut();
    if (context.mounted) {
      context.go('/onboarding');
    }
  }
}

class _DrawerItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isDestructive;

  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ListTile(
          leading: Icon(
            icon,
            color: isDestructive ? Colors.red.shade700 : AppTheme.ink,
            size: 28,
          ),
          title: Text(
            label,
            style: GoogleFonts.spaceGrotesk(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: isDestructive ? Colors.red.shade700 : AppTheme.ink,
              letterSpacing: 0.5,
            ),
          ),
          onTap: onTap,
          contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 24),
          height: 3,
          color: AppTheme.ink,
        ),
      ],
    );
  }
}