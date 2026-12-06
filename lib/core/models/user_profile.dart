class UserProfile {
  final String? gender;
  final String? ageBracket;
  final String? heightCm;
  final String? bodyType;
  final String? stylePreference;

  const UserProfile({
    this.gender,
    this.ageBracket,
    this.heightCm,
    this.bodyType,
    this.stylePreference,
  });

  bool get hasMinimalData => gender != null || ageBracket != null;

  Map<String, dynamic> toMetadataMap() => {
        if (gender != null) 'gender': gender,
        if (ageBracket != null) 'age_bracket': ageBracket,
        if (heightCm != null) 'height_cm': heightCm,
        if (bodyType != null) 'body_type': bodyType,
        if (stylePreference != null) 'style_preference': stylePreference,
      };

  factory UserProfile.fromMetadataMap(Map<String, dynamic>? map) {
    if (map == null) return const UserProfile();
    return UserProfile(
      gender: map['gender'] as String?,
      ageBracket: map['age_bracket'] as String?,
      heightCm: map['height_cm'] as String?,
      bodyType: map['body_type'] as String?,
      stylePreference: map['style_preference'] as String?,
    );
  }
}