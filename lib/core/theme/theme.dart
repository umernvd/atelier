import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  // Hex Colors
  static const Color canvas = Color(0xFFFDF1D6); // Pale Butterscotch
  static const Color primary = Color(0xFF00875A); // Retro Forest Green
  static const Color secondary = Color(0xFFE05D36); // Burnt Terracotta
  static const Color ink = Color(0xFF000000); // Stark Black

  // Global Theme
  static ThemeData get lightTheme {
    return ThemeData(
      scaffoldBackgroundColor: canvas,
      primaryColor: primary,

      // Setup Typography
      textTheme: GoogleFonts.plusJakartaSansTextTheme().copyWith(
        displayLarge: GoogleFonts.spaceGrotesk(
          fontWeight: FontWeight.bold,
          color: ink,
        ),
        titleLarge: GoogleFonts.spaceGrotesk(
          fontWeight: FontWeight.bold,
          color: ink,
        ),
        labelLarge: GoogleFonts.spaceGrotesk(
          fontWeight: FontWeight.bold,
          color: Colors.white, // For buttons
        ),
      ),

      // Global App Bar Theme
      appBarTheme: const AppBarTheme(
        backgroundColor: canvas,
        elevation: 0,
        iconTheme: IconThemeData(color: ink),
        shape: Border(
          bottom: BorderSide(color: ink, width: 3),
        ), // Brutalist bottom border
        titleTextStyle: TextStyle(
          color: ink,
          fontSize: 24,
          fontWeight: FontWeight.bold,
          fontFamily: 'Space Grotesk',
          letterSpacing: 1.2,
        ),
      ),

      // Global Button Theme
      elevatedButtonTheme: ElevatedButtonThemeData(
        style:
            ElevatedButton.styleFrom(
              backgroundColor: primary,
              foregroundColor: Colors.white,
              elevation: 0, // Turn off default shadow
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero, // Sharp corners
                side: BorderSide(color: ink, width: 3), // 3px Black Border
              ),
            ).copyWith(
              // Custom hard shadow
              shadowColor: WidgetStateProperty.all(ink),
              elevation: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.pressed)) {
                  return 0; // Shadow disappears on press
                }
                return 4; // 4px offset shadow otherwise
              }),
            ),
      ),
    );
  }
}
