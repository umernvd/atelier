import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/weather.dart';
import '../utils/app_logger.dart';

class WeatherService {
  final http.Client _client;
  final DateTime Function() _clock;

  WeatherService({
    http.Client? client,
    DateTime Function()? clock,
  })  : _client = client ?? http.Client(),
        _clock = clock ?? DateTime.now;

  Future<WeatherSnapshot> fetchWeatherForCity(String cityName) async {
    // 1. Build URL exactly as Visual Crossing documents.
    //    Comma is allowed in the path; spaces are encoded automatically.
    final city = cityName.trim();
    final uri = Uri.https(
      'weather.visualcrossing.com',
      '/VisualCrossingWebServices/rest/services/timeline/$city',
      {
        'unitGroup': 'metric',
        'include': 'current',
        // Visual Crossing is called from the device, so this key ships in the
        // app; override it with --dart-define=VISUAL_CROSSING_KEY=... to rotate.
        'key': const String.fromEnvironment(
          'VISUAL_CROSSING_KEY',
          defaultValue: 'F4AUEV7STPMTZQWACDGDYHNU4',
        ),
      },
    );

    // 2. Trace the request (debug builds only; the URL may carry a key).
    AppLogger.debug(
      'weather',
      'request ${AppLogger.redactUrl(uri.toString())} for "${city.length > 40 ? '${city.substring(0, 40)}…' : city}"',
    );

    try {
      final response = await _client
          .get(uri)
          .timeout(const Duration(seconds: 15));

      // 3. Trace the raw status (never the body: it contains location data).
      AppLogger.debug('weather', 'status ${response.statusCode}');

      // 4. Fail loudly on non-200.
      if (response.statusCode != 200) {
        throw WeatherException(
          'HTTP ${response.statusCode}: ${response.body}',
        );
      }

      // 5. Ensure the server returned JSON, not an HTML block page.
      final contentType = response.headers['content-type'] ?? '';
      if (!contentType.contains('application/json')) {
        throw WeatherException(
          'Expected JSON but got "$contentType". Body starts: '
          '${response.body.substring(0, response.body.length.clamp(0, 100))}',
        );
      }

      // 6. Parse exactly the fields Visual Crossing returns.
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final current = json['currentConditions'] as Map<String, dynamic>?;
      if (current == null) {
        throw WeatherException('Response missing "currentConditions": $json');
      }

      final temp = (current['temp'] as num).toDouble();
      final condition = current['conditions']?.toString() ?? 'Unknown';
      final resolved = json['resolvedAddress']?.toString() ?? city;

      AppLogger.debug(
        'weather',
        'parsed ${temp.round()}°C, condition length ${condition.length}',
      );

      return WeatherSnapshot(
        city: CityResult(
          name: resolved.split(',').first,
          country: '',
          admin1: '',
          timezone: '',
          latitude: 0.0,
          longitude: 0.0,
        ),
        tempC: temp,
        condition: condition,
        fetchedAt: _clock(),
      );
    } on SocketException catch (e) {
      throw WeatherException('Network unreachable: $e');
    } on TimeoutException {
      throw WeatherException('Request timed out after 15s');
    } on FormatException catch (e) {
      throw WeatherException('Response was not valid JSON: $e');
    }
  }

  Future<void> persist(WeatherSnapshot snapshot) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/weather_${snapshot.city.name.replaceAll(',', '_')}.json');
      await file.writeAsString(jsonEncode(snapshot.toJson()));
    } catch (_) {
      // Persistence is best-effort; ignore failures.
    }
  }

  Future<WeatherSnapshot?> readPersisted(CityResult city) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/weather_${city.name.replaceAll(',', '_')}.json');
      if (!await file.exists()) return null;
      final content = await file.readAsString();
      final json = jsonDecode(content) as Map<String, dynamic>;
      return WeatherSnapshot.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  void close() {
    _client.close();
  }
}