import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/theme.dart';

class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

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
                      // TODO: Navigate to Sign Up
                    },
                  ),
                  const SizedBox(height: 16),
                  BrutalistButton(
                    text: 'LOG IN',
                    backgroundColor: Colors.white,
                    textColor: AppTheme.ink,
                    onPressed: () {
                      // TODO: Navigate to Log In
                    },
                  ),
                  const SizedBox(height: 16),

                  BrutalistButton(
                    text: 'CONTINUE AS GUEST',
                    backgroundColor: AppTheme.secondary,
                    textColor: Colors.white,
                    onPressed: () {
                      context.go('/closet');
                    },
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

// --- REUSABLE NEO-BRUTALIST BUTTON ---
class BrutalistButton extends StatefulWidget {
  final String text;
  final Color backgroundColor;
  final Color textColor;
  final IconData? icon;
  final VoidCallback onPressed;

  const BrutalistButton({
    super.key,
    required this.text,
    required this.backgroundColor,
    required this.textColor,
    required this.onPressed,
    this.icon,
  });

  @override
  State<BrutalistButton> createState() => _BrutalistButtonState();
}

class _BrutalistButtonState extends State<BrutalistButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) {
        setState(() => _isPressed = false);
        widget.onPressed();
      },
      onTapCancel: () => setState(() => _isPressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        transform: Matrix4.translationValues(
          _isPressed ? 4.0 : 0.0,
          _isPressed ? 4.0 : 0.0,
          0.0,
        ),
        decoration: BoxDecoration(
          color: widget.backgroundColor,
          border: Border.all(color: AppTheme.ink, width: 3),
          boxShadow: _isPressed
              ? []
              : [const BoxShadow(color: AppTheme.ink, offset: Offset(4, 4))],
        ),
        width: double.infinity,
        height: 64,
        child: Center(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                widget.text,
                style: GoogleFonts.spaceGrotesk(
                  color: widget.textColor,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              if (widget.icon != null) ...[
                const SizedBox(width: 8),
                Icon(widget.icon, color: widget.textColor),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
