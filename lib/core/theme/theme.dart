import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  // Hex Colors
  static const Color canvas = Color(0xFFFDF1D6); // Pale Butterscotch
  static const Color primary = Color(0xFF00875A); // Retro Forest Green
  static const Color secondary = Color(0xFFE05D36); // Burnt Terracotta
  static const Color ink = Color(0xFF000000); // Stark Black

  // Global Theme - Light only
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

      // Input Decoration Theme (Light)
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: canvas,
        // Kill ALL borders globally — individual widgets own the border
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        labelStyle: GoogleFonts.spaceGrotesk(color: ink.withValues(alpha: 0.6)),
        hintStyle: GoogleFonts.spaceGrotesk(color: ink.withValues(alpha: 0.4)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),

      // Dropdown Menu Theme (Light)
      dropdownMenuTheme: DropdownMenuThemeData(
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: canvas,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          labelStyle: GoogleFonts.spaceGrotesk(color: ink.withValues(alpha: 0.6)),
          hintStyle: GoogleFonts.spaceGrotesk(color: ink.withValues(alpha: 0.4)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
        textStyle: GoogleFonts.spaceGrotesk(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: ink,
        ),
        menuStyle: MenuStyle(
          backgroundColor: WidgetStateProperty.all(canvas),
          elevation: WidgetStateProperty.all(0),
          side: WidgetStateProperty.all(const BorderSide(color: ink, width: 2)),
          shape: WidgetStateProperty.all(
            const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          ),
        ),
      ),

      // Popup Menu Theme (Light)
      popupMenuTheme: PopupMenuThemeData(
        color: canvas,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: ink, width: 2),
        ),
        textStyle: GoogleFonts.spaceGrotesk(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: ink,
        ),
      ),

      // Chip Theme (Light)
      chipTheme: ChipThemeData(
        backgroundColor: canvas,
        selectedColor: primary,
        labelStyle: GoogleFonts.spaceGrotesk(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: ink,
          letterSpacing: 0.8,
        ),
        secondaryLabelStyle: GoogleFonts.spaceGrotesk(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: Colors.white,
          letterSpacing: 0.8,
        ),
        side: const BorderSide(color: ink, width: 2),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),

      // Divider Theme
      dividerTheme: const DividerThemeData(
        color: ink,
        thickness: 2,
      ),
    );
  }
}