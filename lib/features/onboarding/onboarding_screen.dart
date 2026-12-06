import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/brutalist_button.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  bool _isSigningIn = false;

  Future<void> _continueAsGuest() async {
    setState(() => _isSigningIn = true);
    try {
      await Supabase.instance.client.auth.signInAnonymously();
      if (!mounted) return;
      context.go('/closet');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSigningIn = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Guest sign-in failed: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 32.0),
          child: Column(
            children: [
              const Spacer(),

              // --- HERO SECTION ---
              Column(
                children: [
                  Image.asset(
                    'assets/logo/logo.png',
                    width: 196,
                    height: 196,
                    fit: BoxFit.contain,
                  ),
                  const SizedBox(height: 0),
                  Text(
                    'ATELIER',
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 64,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.ink,
                      letterSpacing: -2.0,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'The Operating System for Your Wardrobe.\nDigitize, style, and track.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.ink,
                      height: 1.3,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 56),

              // --- ACTION STACK ---
              Column(
                children: [
                  BrutalistButton(
                    text: 'CREATE ACCOUNT',
                    backgroundColor: AppTheme.primary,
                    textColor: Colors.white,
                    icon: Icons.arrow_forward,
                    onPressed: () {
                      context.push('/auth/sign-up');
                    },
                  ),
                  const SizedBox(height: 16),
                  BrutalistButton(
                    text: 'SIGN IN',
                    backgroundColor: AppTheme.primary,
                    textColor: Colors.white,
                    onPressed: () {
                      context.push('/auth/sign-in');
                    },
                  ),
                  const SizedBox(height: 16),

                  BrutalistButton(
                    text: _isSigningIn ? 'SIGNING IN...' : 'CONTINUE AS GUEST',
                    backgroundColor: _isSigningIn
                        ? AppTheme.primary.withValues(alpha: 0.6)
                        : AppTheme.secondary,
                    textColor: Colors.white,
                    onPressed: _isSigningIn ? () {} : _continueAsGuest,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Guest closet stays on this device and is cleared on sign-out.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: AppTheme.ink.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}
