import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/weather.dart';
import '../providers/weather_providers.dart';
import '../theme/theme.dart';
import '../widgets/brutalist_button.dart';

class AtelierHeader extends ConsumerWidget implements PreferredSizeWidget {
  final String title;
  final bool showMenuIcon;
  final VoidCallback? onMenuPressed;
  final Widget? trailing;

  const AtelierHeader({
    super.key,
    this.title = 'ATELIER',
    this.showMenuIcon = true,
    this.onMenuPressed,
    this.trailing,
  });

  @override
  Size get preferredSize => const Size.fromHeight(70);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final weatherAsync = ref.watch(weatherProvider);
    final selectedCity = ref.watch(selectedCityProvider);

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
            child: trailing ??
                _WeatherChip(
                  weatherAsync: weatherAsync,
                  selectedCity: selectedCity,
                  onTap: () => _showCityPicker(context, ref),
                ),
          ),
        ],
      ),
    );
  }

  Future<void> _showCityPicker(BuildContext context, WidgetRef ref) async {
    final weatherService = ref.read(weatherServiceProvider);

    final snapshot = await showModalBottomSheet<WeatherSnapshot?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.canvas,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.zero,
        side: BorderSide(color: AppTheme.ink, width: 3),
      ),
      builder: (ctx) => _CityPickerSheet(
        onSearch: (cityName) => weatherService.fetchWeatherForCity(cityName),
      ),
    );

    if (!context.mounted) {
      return;
    }
    if (snapshot != null) {
      ref.read(selectedCityProvider.notifier).setCity(snapshot);
    }
  }
}

class _CityPickerSheet extends StatefulWidget {
  final Future<WeatherSnapshot> Function(String) onSearch;

  const _CityPickerSheet({
    required this.onSearch,
  });

  @override
  State<_CityPickerSheet> createState() => _CityPickerSheetState();
}

class _CityPickerSheetState extends State<_CityPickerSheet> {
  late final TextEditingController _controller;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _searchCity() async {
    final cityName = _controller.text.trim();
    if (cityName.isEmpty) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final snapshot = await widget.onSearch(cityName);

      if (!mounted) return;

      // Return the snapshot via Navigator.pop - the caller will handle state updates
      Navigator.pop(context, snapshot);
    } on WeatherException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Could not fetch weather. Please try again.';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.5,
      minChildSize: 0.35,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return SingleChildScrollView(
          controller: scrollController,
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 16,
            bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'SELECT CITY',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.ink,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: AppTheme.ink, width: 2),
                ),
                child: TextField(
                  controller: _controller,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.ink,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Enter city name (e.g., London,UK)',
                    hintStyle: GoogleFonts.spaceGrotesk(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.ink.withValues(alpha: 0.4),
                    ),
                    prefixIcon: Icon(Icons.search, color: AppTheme.ink.withValues(alpha: 0.6)),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    isDense: true,
                  ),
                  onSubmitted: (_) => _searchCity(),
                ),
              ),
              const SizedBox(height: 12),
              BrutalistButton(
                text: _isLoading ? 'SEARCHING...' : 'SEARCH',
                backgroundColor: _isLoading
                    ? AppTheme.primary.withValues(alpha: 0.6)
                    : AppTheme.primary,
                textColor: Colors.white,
                onPressed: _isLoading ? () {} : _searchCity,
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  _errorMessage!,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    color: Colors.red.shade700,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                'Powered by Visual Crossing',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.ink.withValues(alpha: 0.4),
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _WeatherChip extends ConsumerWidget {
  final AsyncValue<WeatherSnapshot?> weatherAsync;
  final CityResult? selectedCity;
  final VoidCallback onTap;

  const _WeatherChip({
    required this.weatherAsync,
    required this.selectedCity,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return weatherAsync.when(
      data: (snapshot) => _buildChip(snapshot),
      loading: () => _buildChip(null, isLoading: true),
      error: (_, _) => _buildChip(null, hasError: true),
    );
  }

  Widget _buildChip(WeatherSnapshot? snapshot, {bool isLoading = false, bool hasError = false}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.zero,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: AppTheme.ink, width: 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isLoading)
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary),
              )
            else if (snapshot != null)
              _weatherIcon(snapshot.condition)
            else
              const Icon(Icons.wb_sunny, color: AppTheme.primary, size: 16),
            const SizedBox(width: 4),
            if (snapshot != null)
              Text(
                '${snapshot.tempC.round()}°C',
                style: GoogleFonts.spaceGrotesk(
                  color: AppTheme.ink,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              )
            else if (selectedCity != null)
              Text(
                '--°C',
                style: GoogleFonts.spaceGrotesk(
                  color: AppTheme.ink.withValues(alpha: 0.5),
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              )
            else
              Text(
                'SET CITY',
                style: GoogleFonts.spaceGrotesk(
                  color: AppTheme.ink.withValues(alpha: 0.5),
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  letterSpacing: 1,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _weatherIcon(String condition) {
    final lower = condition.toLowerCase();
    IconData icon;
    Color color;
    if (lower.contains('sun') || lower.contains('clear')) {
      icon = Icons.wb_sunny;
      color = AppTheme.secondary;
    } else if (lower.contains('cloud') || lower.contains('overcast')) {
      icon = Icons.wb_cloudy;
      color = AppTheme.primary;
    } else if (lower.contains('fog') || lower.contains('mist') || lower.contains('haze')) {
      icon = Icons.cloud;
      color = AppTheme.ink.withValues(alpha: 0.5);
    } else if (lower.contains('drizzle')) {
      icon = Icons.grain;
      color = AppTheme.primary;
    } else if (lower.contains('rain') || lower.contains('shower')) {
      icon = Icons.water_drop;
      color = AppTheme.primary;
    } else if (lower.contains('snow') || lower.contains('sleet') || lower.contains('ice')) {
      icon = Icons.ac_unit;
      color = AppTheme.primary;
    } else if (lower.contains('thunder') || lower.contains('storm')) {
      icon = Icons.flash_on;
      color = AppTheme.secondary;
    } else {
      icon = Icons.help_outline;
      color = AppTheme.ink.withValues(alpha: 0.4);
    }
    return Icon(icon, color: color, size: 16);
  }
}