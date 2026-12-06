class ClothingItem {
  final String? id;

  /// Bucket-relative storage path (for example
  /// `cleaned/<uid>/1234567890.png`). Never a public URL — the bucket is
  /// private and the UI resolves a short-lived signed URL.
  final String? imagePath;
  final String? category;
  final String? color;
  final String? fabric;
  final String? season;
  final String? userId;
  final DateTime createdAt;
  final int sortOrder;

  const ClothingItem({
    this.id,
    required this.imagePath,
    required this.category,
    required this.color,
    required this.fabric,
    required this.season,
    required this.userId,
    required this.createdAt,
    this.sortOrder = 0,
  });

  factory ClothingItem.fromMap(Map<String, dynamic> map) {
    return ClothingItem(
      id: map['id']?.toString(),
      // `image_url` is accepted so caches written before the private-bucket
      // migration still load.
      imagePath: (map['image_path'] ?? map['image_url']) as String?,
      category: map['category'] as String?,
      color: map['color'] as String?,
      fabric: map['fabric'] as String?,
      season: map['season'] as String?,
      userId: map['user_id'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      sortOrder: map['sort_order'] as int? ?? 0,
    );
  }

  Map<String, dynamic> toInsertMap() {
    return {
      'image_path': imagePath,
      'category': category,
      'color': color,
      'fabric': fabric,
      'season': season,
      'user_id': userId,
      'created_at': createdAt.toIso8601String(),
    };
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'image_path': imagePath,
        'category': category,
        'color': color,
        'fabric': fabric,
        'season': season,
        'user_id': userId,
        'created_at': createdAt.toIso8601String(),
        'sort_order': sortOrder,
      };

  String toPromptString() {
    final parts = <String>[];
    if (color != null && color!.isNotEmpty) parts.add(color!);
    if (category != null && category!.isNotEmpty) parts.add(category!);
    if (fabric != null && fabric!.isNotEmpty) parts.add(fabric!);
    if (season != null && season!.isNotEmpty) {
      parts.add('($season)');
    }
    if (parts.isEmpty) return 'Unknown item';
    return parts.join(' ');
  }
}
