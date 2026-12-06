class CityResult {
  final String name;
  final String country;
  final String admin1;
  final String timezone;
  final double latitude;
  final double longitude;

  const CityResult({
    required this.name,
    required this.country,
    required this.admin1,
    required this.timezone,
    required this.latitude,
    required this.longitude,
  });

  factory CityResult.fromJson(Map<String, dynamic> json) {
    return CityResult(
      name: json['name'] as String? ?? '',
      country: json['country'] as String? ?? '',
      admin1: json['admin1'] as String? ?? '',
      timezone: json['timezone'] as String? ?? '',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
    );
  }

  String get displayName {
    final parts = <String>[name];
    if (admin1.isNotEmpty) parts.add(admin1);
    if (country.isNotEmpty) parts.add(country);
    return parts.join(', ');
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'country': country,
    'admin1': admin1,
    'timezone': timezone,
    'latitude': latitude,
    'longitude': longitude,
  };

  factory CityResult.fromMap(Map<String, dynamic> map) {
    return CityResult(
      name: map['name'] as String? ?? '',
      country: map['country'] as String? ?? '',
      admin1: map['admin1'] as String? ?? '',
      timezone: map['timezone'] as String? ?? '',
      latitude: (map['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 0.0,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CityResult &&
          runtimeType == other.runtimeType &&
          name == other.name &&
          country == other.country &&
          admin1 == other.admin1;

  @override
  int get hashCode => Object.hash(name, country, admin1);

  @override
  String toString() => 'CityResult(name: $name, country: $country, admin1: $admin1)';
}

class WeatherSnapshot {
  final CityResult city;
  final double tempC;
  final String condition;
  final DateTime fetchedAt;

  const WeatherSnapshot({
    required this.city,
    required this.tempC,
    required this.condition,
    required this.fetchedAt,
  });

  Map<String, dynamic> toJson() => {
    'city': city.toJson(),
    'tempC': tempC,
    'condition': condition,
    'fetchedAt': fetchedAt.toIso8601String(),
  };

  factory WeatherSnapshot.fromJson(Map<String, dynamic> json) {
    return WeatherSnapshot(
      city: CityResult.fromJson(json['city'] as Map<String, dynamic>),
      tempC: (json['tempC'] as num).toDouble(),
      condition: json['condition'] as String? ?? '',
      fetchedAt: DateTime.parse(json['fetchedAt'] as String),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WeatherSnapshot &&
          runtimeType == other.runtimeType &&
          city == other.city &&
          tempC == other.tempC &&
          condition == other.condition &&
          fetchedAt == other.fetchedAt;

  @override
  int get hashCode =>
      city.hashCode ^ tempC.hashCode ^ condition.hashCode ^ fetchedAt.hashCode;

  @override
  String toString() =>
      'WeatherSnapshot(city: ${city.displayName}, tempC: $tempC, condition: $condition)';
}

class WeatherException implements Exception {
  final String message;

  const WeatherException(this.message);

  @override
  String toString() => message;
}