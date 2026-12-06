import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models/clothing_item.dart';
import '../../core/providers/auth_providers.dart';
import '../../core/services/closet_cache_service.dart';
import 'closet_controller.dart';

/// Filter categories for closet
enum ClosetFilterCategory { all, tops, bottoms, shoes, accessories, outerwear }

/// Sort options for closet
enum ClosetSortBy { newest, oldest, name, color, season, custom }

/// Closet filters state
class ClosetFilters {
  final String searchQuery;
  final List<String> categories;
  final List<String> colors;
  final List<String> seasons;
  final List<String> fabrics;
  final ClosetSortBy sortBy;

  const ClosetFilters({
    this.searchQuery = '',
    this.categories = const [],
    this.colors = const [],
    this.seasons = const [],
    this.fabrics = const [],
    this.sortBy = ClosetSortBy.newest,
  });

  ClosetFilters copyWith({
    String? searchQuery,
    List<String>? categories,
    List<String>? colors,
    List<String>? seasons,
    List<String>? fabrics,
    ClosetSortBy? sortBy,
  }) {
    return ClosetFilters(
      searchQuery: searchQuery ?? this.searchQuery,
      categories: categories ?? this.categories,
      colors: colors ?? this.colors,
      seasons: seasons ?? this.seasons,
      fabrics: fabrics ?? this.fabrics,
      sortBy: sortBy ?? this.sortBy,
    );
  }

  bool get hasActiveFilters =>
      searchQuery.isNotEmpty ||
      categories.isNotEmpty ||
      colors.isNotEmpty ||
      seasons.isNotEmpty ||
      fabrics.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ClosetFilters &&
          runtimeType == other.runtimeType &&
          searchQuery == other.searchQuery &&
          _listEquals(categories, other.categories) &&
          _listEquals(colors, other.colors) &&
          _listEquals(seasons, other.seasons) &&
          _listEquals(fabrics, other.fabrics) &&
          sortBy == other.sortBy;

  @override
  int get hashCode => Object.hash(
    searchQuery,
    Object.hashAll(categories),
    Object.hashAll(colors),
    Object.hashAll(seasons),
    Object.hashAll(fabrics),
    sortBy,
  );

  bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Notifier for closet filters
class ClosetFiltersNotifier extends Notifier<ClosetFilters> {
  @override
  ClosetFilters build() => const ClosetFilters();

  void setSearchQuery(String query) =>
      state = state.copyWith(searchQuery: query);

  void toggleCategory(String category) {
    final cats = List<String>.from(state.categories);
    if (cats.contains(category)) {
      cats.remove(category);
    } else {
      cats.add(category);
    }
    state = state.copyWith(categories: cats);
  }

  void toggleColor(String color) {
    final cols = List<String>.from(state.colors);
    if (cols.contains(color)) {
      cols.remove(color);
    } else {
      cols.add(color);
    }
    state = state.copyWith(colors: cols);
  }

  void toggleSeason(String season) {
    final seas = List<String>.from(state.seasons);
    if (seas.contains(season)) {
      seas.remove(season);
    } else {
      seas.add(season);
    }
    state = state.copyWith(seasons: seas);
  }

  void toggleFabric(String fabric) {
    final fabs = List<String>.from(state.fabrics);
    if (fabs.contains(fabric)) {
      fabs.remove(fabric);
    } else {
      fabs.add(fabric);
    }
    state = state.copyWith(fabrics: fabs);
  }

  void setSortBy(ClosetSortBy sortBy) => state = state.copyWith(sortBy: sortBy);

  void clearFilters() => state = const ClosetFilters();

  void clearCategoryFilters() => state = state.copyWith(categories: []);
  void clearColorFilters() => state = state.copyWith(colors: []);
  void clearSeasonFilters() => state = state.copyWith(seasons: []);
  void clearFabricFilters() => state = state.copyWith(fabrics: []);
}

final closetFiltersProvider =
    NotifierProvider<ClosetFiltersNotifier, ClosetFilters>(
      ClosetFiltersNotifier.new,
    );

/// Selection state for multi-select mode
class ClosetSelectionNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => {};

  void toggle(String id) {
    final selection = Set<String>.from(state);
    if (selection.contains(id)) {
      selection.remove(id);
    } else {
      selection.add(id);
    }
    state = selection;
  }

  void selectAll(Iterable<String> ids) {
    state = Set<String>.from(ids);
  }

  void clear() => state = {};
}

final closetSelectionProvider =
    NotifierProvider<ClosetSelectionNotifier, Set<String>>(
      ClosetSelectionNotifier.new,
    );

/// Tracks IDs of items that have been swiped away but not yet confirmed deleted by the backend.
final optimisticallyDeletedIdsProvider = StateProvider<Set<String>>(
  (ref) => {},
);

/// Filtered and sorted closet items (derived from closetControllerProvider + filters)
final filteredClosetProvider = Provider.autoDispose<List<ClothingItem>>((ref) {
  final itemsAsync = ref.watch(closetControllerProvider);
  final filters = ref.watch(closetFiltersProvider);

  return itemsAsync.when(
    data: (items) => _applyFilters(items, filters),
    loading: () => [],
    error: (_, _) => [],
  );
});

/// Apply all filters and sorting to items
List<ClothingItem> _applyFilters(
  List<ClothingItem> items,
  ClosetFilters filters,
) {
  var result = List<ClothingItem>.from(items);

  // Search query (case-insensitive, matches category, color, fabric, season)
  if (filters.searchQuery.isNotEmpty) {
    final query = filters.searchQuery.toLowerCase().trim();
    result = result.where((item) {
      final text = [
        item.category ?? '',
        item.color ?? '',
        item.fabric ?? '',
        item.season ?? '',
      ].join(' ').toLowerCase();
      return text.contains(query);
    }).toList();
  }

  // Category filter
  if (filters.categories.isNotEmpty) {
    result = result.where((item) {
      final itemCats = _extractCategories((item.category ?? '').toLowerCase());
      return filters.categories.any((c) => itemCats.contains(c.toLowerCase()));
    }).toList();
  }

  // Color filter
  if (filters.colors.isNotEmpty) {
    result = result
        .where(
          (item) =>
              (item.color ?? '').isNotEmpty &&
              filters.colors.any(
                (c) =>
                    (item.color ?? '').toLowerCase().contains(c.toLowerCase()),
              ),
        )
        .toList();
  }

  // Season filter
  if (filters.seasons.isNotEmpty) {
    result = result
        .where(
          (item) =>
              (item.season ?? '').isNotEmpty &&
              filters.seasons.any(
                (s) =>
                    (item.season ?? '').toLowerCase().contains(s.toLowerCase()),
              ),
        )
        .toList();
  }

  // Fabric filter
  if (filters.fabrics.isNotEmpty) {
    result = result
        .where(
          (item) =>
              (item.fabric ?? '').isNotEmpty &&
              filters.fabrics.any(
                (f) =>
                    (item.fabric ?? '').toLowerCase().contains(f.toLowerCase()),
              ),
        )
        .toList();
  }

  // Sort
  switch (filters.sortBy) {
    case ClosetSortBy.newest:
      result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      break;
    case ClosetSortBy.oldest:
      result.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      break;
    case ClosetSortBy.name:
      result.sort((a, b) => (a.category ?? '').compareTo(b.category ?? ''));
      break;
    case ClosetSortBy.color:
      result.sort((a, b) => (a.color ?? '').compareTo(b.color ?? ''));
      break;
    case ClosetSortBy.season:
      result.sort((a, b) => (a.season ?? '').compareTo(b.season ?? ''));
      break;
    case ClosetSortBy.custom:
      // Sort by sort_order then created_at (handled by DB query)
      result.sort((a, b) {
        if (a.sortOrder != b.sortOrder)
          return a.sortOrder.compareTo(b.sortOrder);
        return b.createdAt.compareTo(a.createdAt);
      });
      break;
  }

  return result;
}

/// Extract category keywords from free-text category field
List<String> _extractCategories(String category) {
  final keywords = <String>{};
  if (category.contains('shirt') ||
      category.contains('top') ||
      category.contains('blouse') ||
      category.contains('t-shirt') ||
      category.contains('tee')) {
    keywords.add('tops');
  }
  if (category.contains('pant') ||
      category.contains('jean') ||
      category.contains('trouser') ||
      category.contains('short') ||
      category.contains('skirt') ||
      category.contains('bottom')) {
    keywords.add('bottoms');
  }
  if (category.contains('shoe') ||
      category.contains('sneaker') ||
      category.contains('boot') ||
      category.contains('heel') ||
      category.contains('sandal') ||
      category.contains('loafer')) {
    keywords.add('shoes');
  }
  if (category.contains('bag') ||
      category.contains('purse') ||
      category.contains('accessory') ||
      category.contains('jewel') ||
      category.contains('watch') ||
      category.contains('belt') ||
      category.contains('hat') ||
      category.contains('scarf') ||
      category.contains('glove')) {
    keywords.add('accessories');
  }
  if (category.contains('jacket') ||
      category.contains('coat') ||
      category.contains('blazer') ||
      category.contains('hoodie') ||
      category.contains('sweater') ||
      category.contains('cardigan') ||
      category.contains('outerwear') ||
      category.contains('vest')) {
    keywords.add('outerwear');
  }
  if (keywords.isEmpty && category.isNotEmpty) {
    keywords.add('all');
  }
  return keywords.toList();
}

/// Available filter options (derived from current closet items)
final closetFilterOptionsProvider = Provider.autoDispose<ClosetFilterOptions>((
  ref,
) {
  final itemsAsync = ref.watch(closetControllerProvider);
  return itemsAsync.when(
    data: (items) => _computeFilterOptions(items),
    loading: () => const ClosetFilterOptions(),
    error: (_, _) => const ClosetFilterOptions(),
  );
});

class ClosetFilterOptions {
  final List<String> categories;
  final List<String> colors;
  final List<String> seasons;
  final List<String> fabrics;

  const ClosetFilterOptions({
    this.categories = const [],
    this.colors = const [],
    this.seasons = const [],
    this.fabrics = const [],
  });
}

ClosetFilterOptions _computeFilterOptions(List<ClothingItem> items) {
  final cats = <String>{};
  final cols = <String>{};
  final seas = <String>{};
  final fabs = <String>{};

  for (final item in items) {
    // Categories from keywords
    cats.addAll(_extractCategories((item.category ?? '').toLowerCase()));
    // Colors
    if ((item.color ?? '').isNotEmpty) cols.add(item.color!);
    // Seasons
    if ((item.season ?? '').isNotEmpty) seas.add(item.season!);
    // Fabrics
    if ((item.fabric ?? '').isNotEmpty) fabs.add(item.fabric!);
  }

  return ClosetFilterOptions(
    categories: cats.toList()..sort(),
    colors: cols.toList()..sort(),
    seasons: seas.toList()..sort(),
    fabrics: fabs.toList()..sort(),
  );
}

/// Reorder controller for drag-drop
final closetReorderProvider = Provider<ClosetReorderActions>(
  (ref) => ClosetReorderActions(ref),
);

class ClosetReorderActions {
  final Ref _ref;
  ClosetReorderActions(this._ref);

  Future<void> reorder(int oldIndex, int newIndex) async {
    final items = List<ClothingItem>.from(_ref.read(filteredClosetProvider));
    if (items.isEmpty) return;

    if (newIndex > oldIndex) newIndex--;
    final item = items.removeAt(oldIndex);
    items.insert(newIndex, item);

    // Optimistic update - we need to update the source provider
    // For now, just invalidate to refetch with new sort_order
    await _persistSortOrder(items);
    _ref.invalidate(closetControllerProvider);
  }

  Future<void> _persistSortOrder(List<ClothingItem> items) async {
    final updates = <Future>[];
    for (int i = 0; i < items.length; i++) {
      final item = items[i];
      if (item.id != null) {
        updates.add(
          Supabase.instance.client
              .from('clothing_items')
              .update({'sort_order': i})
              .eq('id', item.id!),
        );
      }
    }
    await Future.wait(updates);
  }
}

/// Selection actions for bulk operations
final closetSelectionActionsProvider = Provider<ClosetSelectionActions>(
  (ref) => ClosetSelectionActions(ref),
);

class ClosetSelectionActions {
  final Ref _ref;
  ClosetSelectionActions(this._ref);

  Future<void> deleteSelected([Iterable<String>? ids]) async {
    final selection = _ref.read(closetSelectionProvider);
    final idsToDelete = ids ?? selection;
    if (idsToDelete.isEmpty) return;

    final idsToDeleteList = idsToDelete.toList();

    // 1. Delete from backend
    await Supabase.instance.client
        .from('clothing_items')
        .delete()
        .inFilter('id', idsToDeleteList);

    // 2. Update the cache to remove deleted items
    final userId = _ref.read(authUserIdProvider);
    if (userId != null) {
      final cachedList = await ClosetCacheService.load(userId);
      if (cachedList != null) {
        final updatedCache = cachedList
            .where(
              (item) => item.id != null && !idsToDeleteList.contains(item.id),
            )
            .toList();
        if (updatedCache.isEmpty) {
          await ClosetCacheService.clear(userId: userId);
        } else {
          await ClosetCacheService.save(userId, updatedCache);
        }
      }
    }

    // 3. Invalidate to trigger a fresh fetch
    _ref.invalidate(closetControllerProvider);
    if (ids == null) {
      _ref.read(closetSelectionProvider.notifier).clear();
    }
  }

  Future<void> exportSelected() async {
    final selectedIds = _ref.read(closetSelectionProvider);
    if (selectedIds.isEmpty) return;

    _ref
        .read(closetControllerProvider)
        .asData
        ?.value
        .where((i) => i.id != null && selectedIds.contains(i.id))
        .toList();

    // TODO: Implement export logic with share_plus
  }

  void clearSelection() => _ref.read(closetSelectionProvider.notifier).clear();
}
