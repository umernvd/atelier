import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/theme.dart';
import 'brutalist_button.dart';

/// Reusable empty state widget with illustration, title, message, and CTA
class EmptyState extends StatelessWidget {
  final String illustration; // Asset path to SVG/PNG
  final String title;
  final String message;
  final String? ctaText;
  final VoidCallback? onCtaTap;
  final IconData? ctaIcon;
  final double illustrationSize;

  const EmptyState({
    super.key,
    required this.illustration,
    required this.title,
    required this.message,
    this.ctaText,
    this.onCtaTap,
    this.ctaIcon,
    this.illustrationSize = 200,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Illustration
            _buildIllustration(),
            const SizedBox(height: 24),

            // Title
            Text(
              title,
              style: GoogleFonts.spaceGrotesk(
                fontSize: 24,
                fontWeight: FontWeight.w900,
                color: AppTheme.ink,
                letterSpacing: -0.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),

            // Message
            Text(
              message,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                height: 1.5,
                color: AppTheme.ink.withValues(alpha: 0.7),
              ),
              textAlign: TextAlign.center,
            ),

            // CTA Button
            if (ctaText != null && onCtaTap != null) ...[
              const SizedBox(height: 24),
              BrutalistButton(
                text: ctaText!,
                backgroundColor: AppTheme.primary,
                textColor: Colors.white,
                icon: ctaIcon,
                onPressed: onCtaTap!,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildIllustration() {
    // Try to load as SVG first, then as image
    if (illustration.endsWith('.svg')) {
      return SizedBox(
        width: illustrationSize,
        height: illustrationSize,
        child: Image.asset(
          illustration,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => _fallbackIcon(),
        ),
      );
    }

    return SizedBox(
      width: illustrationSize,
      height: illustrationSize,
      child: Image.asset(
        illustration,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => _fallbackIcon(),
      ),
    );
  }

  Widget _fallbackIcon() {
    return Container(
      width: illustrationSize,
      height: illustrationSize,
      decoration: BoxDecoration(
        color: AppTheme.canvas,
        border: Border.all(color: AppTheme.ink, width: 3),
        boxShadow: const [BoxShadow(color: AppTheme.ink, offset: Offset(4, 4))],
      ),
      child: const Icon(Icons.inventory_2, size: 80, color: AppTheme.ink),
    );
  }
}

/// Predefined empty states for common scenarios
class EmptyStates {
  static EmptyState closetEmpty({VoidCallback? onAddItem}) => EmptyState(
        illustration: 'assets/illustrations/closet_empty.svg',
        title: 'YOUR CLOSET IS EMPTY',
        message: 'Start building your digital wardrobe by capturing your first item.',
        ctaText: 'ADD FIRST ITEM',
        ctaIcon: Icons.add,
        onCtaTap: onAddItem ?? () {},
      );

  static EmptyState styleMeEmpty({VoidCallback? onAddItem}) => EmptyState(
        illustration: 'assets/illustrations/style_me_empty.svg',
        title: 'NEED MORE ITEMS',
        message: 'Add at least 3 items to your closet to unlock AI styling suggestions.',
        ctaText: 'ADD ITEMS TO UNLOCK',
        ctaIcon: Icons.auto_awesome,
        onCtaTap: onAddItem ?? () {},
      );

  static EmptyState noCameraPermission({VoidCallback? onOpenSettings}) => EmptyState(
        illustration: 'assets/illustrations/no_camera.svg',
        title: 'CAMERA PERMISSION REQUIRED',
        message: 'Enable camera access in settings to capture clothing items.',
        ctaText: 'OPEN SETTINGS',
        ctaIcon: Icons.settings,
        onCtaTap: onOpenSettings ?? () {},
      );

  static EmptyState noItems({VoidCallback? onAddItem}) => EmptyState(
        illustration: 'assets/illustrations/no_items.svg',
        title: 'NO ITEMS FOUND',
        message: 'Try adjusting your search or filters.',
        ctaText: 'CLEAR FILTERS',
        ctaIcon: Icons.filter_list_off,
        onCtaTap: onAddItem ?? () {},
      );

  static EmptyState error({
    required String message,
    VoidCallback? onRetry,
  }) => EmptyState(
        illustration: 'assets/illustrations/error.svg',
        title: 'SOMETHING WENT WRONG',
        message: message,
        ctaText: 'TRY AGAIN',
        ctaIcon: Icons.refresh,
        onCtaTap: onRetry ?? () {},
      );

  static EmptyState offline({VoidCallback? onRetry}) => EmptyState(
        illustration: 'assets/illustrations/offline.svg',
        title: 'YOU\'RE OFFLINE',
        message: 'Changes will sync when you\'re back online.',
        ctaText: 'RETRY',
        ctaIcon: Icons.wifi_off,
        onCtaTap: onRetry ?? () {},
      );
}