import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../models/weather.dart';
import '../services/weather_service.dart';
import '../utils/app_logger.dart';

final weatherServiceProvider = Provider<WeatherService>((ref) {
  final service = WeatherService(client: http.Client());
  ref.onDispose(service.close);
  return service;
});

class SelectedCityNotifier extends Notifier<CityResult?> {
  @override
  CityResult? build() {
    // In a real app, you'd read from shared_preferences or local file.
    // For now, return null (no city selected).
    return null;
  }

  void setCity(WeatherSnapshot snapshot) {
    state = CityResult(
      name: snapshot.city.name,
      country: snapshot.city.country,
      admin1: snapshot.city.admin1,
      timezone: snapshot.city.timezone,
      latitude: snapshot.city.latitude,
      longitude: snapshot.city.longitude,
    );
    AppLogger.debug('weather', 'city set: ${snapshot.city.displayName}');
    // Invalidate weather provider to trigger fresh fetch for the new city
    ref.invalidate(weatherProvider);
  }

  void clearCity() {
    state = null;
    ref.invalidate(weatherProvider);
  }
}

final selectedCityProvider =
    NotifierProvider<SelectedCityNotifier, CityResult?>(SelectedCityNotifier.new);

final weatherProvider = FutureProvider.autoDispose<WeatherSnapshot?>((ref) async {
  final city = ref.watch(selectedCityProvider);
  if (city == null) return null;

  final svc = ref.watch(weatherServiceProvider);
  WeatherSnapshot? cached;

  try {
    cached = await svc.readPersisted(city);
    final now = DateTime.now();

    if (cached != null &&
        now.difference(cached.fetchedAt) < const Duration(hours: 1)) {
      _scheduleRefresh(ref, cached.fetchedAt);
      return cached;
    }

    final fresh = await svc.fetchWeatherForCity(city.displayName);
    await svc.persist(fresh);
    _scheduleRefresh(ref, fresh.fetchedAt);
    return fresh;
  } catch (e) {
    // Weather is cosmetic: never throw into the header. Degrade to the last
    // cached snapshot (or null => "--°C" / "SET CITY").
    AppLogger.warn('weather', 'weather fetch failed; using cached or empty', e);
    return cached;
  }
});

Timer? _scheduleRefresh(Ref ref, DateTime fetchedAt) {
  final elapsed = DateTime.now().difference(fetchedAt);
  final remaining = const Duration(hours: 1) - elapsed;
  if (remaining <= Duration.zero) return null;

  final timer = Timer(remaining, () {
    ref.invalidateSelf();
  });

  ref.onDispose(timer.cancel);
  return timer;
}