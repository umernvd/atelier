import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/theme.dart';

class AtelierHeader extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String weatherText;
  final bool showMenuIcon;
  final VoidCallback? onMenuPressed;
  final Widget? trailing;

  const AtelierHeader({
    super.key,
    this.title = 'ATELIER',
    this.weatherText = '22°C',
    this.showMenuIcon = true,
    this.onMenuPressed,
    this.trailing,
  });

  @override
  Size get preferredSize => const Size.fromHeight(70);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppTheme.ink, width: 3)),
        boxShadow: [BoxShadow(color: AppTheme.ink, offset: Offset(0, 4))],
      ),
      child: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: AppTheme.canvas,
        elevation: 0,
        leading: showMenuIcon
            ? IconButton(
                icon: const Icon(Icons.menu, color: AppTheme.ink, size: 32),
                onPressed: onMenuPressed ?? () {},
              )
            : null,
        title: Text(
          title,
          style: GoogleFonts.spaceGrotesk(
            color: AppTheme.ink,
            fontWeight: FontWeight.w900,
            fontSize: 28,
            letterSpacing: -1.0,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16.0, top: 12, bottom: 12),
            child: trailing ?? _WeatherChip(weatherText: weatherText),
          ),
        ],
      ),
    );
  }
}

class _WeatherChip extends StatelessWidget {
  final String weatherText;

  const _WeatherChip({required this.weatherText});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppTheme.ink, width: 2),
      ),
      child: Row(
        children: [
          const Icon(Icons.wb_sunny, color: AppTheme.primary, size: 16),
          const SizedBox(width: 4),
          Text(
            weatherText,
            style: GoogleFonts.spaceGrotesk(
              color: AppTheme.ink,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}
