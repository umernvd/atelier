import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models/clothing_item.dart';
import '../../core/services/guest_closet_service.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/brutalist_button.dart';
import '../../core/widgets/clothing_image.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/refreshable_list_view.dart';
import 'closet_controller.dart';
import 'closet_providers.dart';

class ClosetScreen extends ConsumerStatefulWidget {
  const ClosetScreen({super.key});

  @override
  ConsumerState<ClosetScreen> createState() => _ClosetScreenState();
}

class _ClosetScreenState extends ConsumerState<ClosetScreen> {
  final _searchController = TextEditingController();
  // ignore: prefer_final_fields - mutated via setState in multiple locations
  bool _showFilters = false;
  Timer? _debounceTimer;

  @override
  void dispose() {
    _searchController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final itemsAsync = ref.watch(closetControllerProvider);
    final filteredItems = ref.watch(filteredClosetProvider);
    final filters = ref.watch(closetFiltersProvider);
    final filterOptions = ref.watch(closetFilterOptionsProvider);
    final selection = ref.watch(closetSelectionProvider);
    final inSelectionMode = selection.isNotEmpty;

    // Listen for closetControllerProvider to complete (backend confirms new list)
    ref.listen(closetControllerProvider, (previous, next) {
      if (next.hasValue) {
        ref.read(optimisticallyDeletedIdsProvider.notifier).state = {};
      }
    });

    // Sync search controller with filter state
    if (_searchController.text != filters.searchQuery) {
      _searchController.text = filters.searchQuery;
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: RefreshableListView(
        onRefresh: () async => ref.invalidate(closetControllerProvider),
        enabled: !inSelectionMode,
        child: CustomScrollView(
          slivers: [
            // Header
            SliverToBoxAdapter(child: _buildHeader(inSelectionMode)),

            // Search Bar
            SliverToBoxAdapter(child: _buildSearchBar()),

            // Filter Chips (collapsible)
            if (_showFilters)
              SliverToBoxAdapter(child: _buildFilterChips(filterOptions)),

            // Selection Toolbar (when in selection mode)
            if (inSelectionMode)
              SliverToBoxAdapter(
                child: _buildSelectionToolbar(selection.length),
              ),

            // Content
            itemsAsync.when(
              loading: () => _buildLoadingSliver(),
              error: (_, _) => _buildErrorSliver(),
              data: (inventory) {
                if (inventory.isEmpty) {
                  return _buildEmptyStateSliver(inSelectionMode);
                }
                return _buildGridSliver(filteredItems, inSelectionMode);
              },
            ),
          ],
        ),
      ),
      floatingActionButton: _buildFAB(itemsAsync, inSelectionMode),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
    );
  }

  // ===== Header =====
  Widget _buildHeader(bool inSelectionMode) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  inSelectionMode
                      ? '${ref.watch(closetSelectionProvider).length} SELECTED'
                      : 'CURRENT\nINVENTORY',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    color: Theme.of(context).textTheme.displayLarge?.color,
                    height: 1.0,
                    letterSpacing: -1.0,
                  ),
                ),
                const SizedBox(height: 8),
                if (!inSelectionMode)
                  Consumer(
                    builder: (context, ref, _) {
                      final filtered = ref.watch(filteredClosetProvider);
                      return Text(
                        'SYSTEM LOG: ${filtered.length} ITEMS INDEXED',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(
                            context,
                          ).textTheme.bodyMedium?.color?.withValues(alpha: 0.6),
                          letterSpacing: 1.5,
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
          Row(
            children: [
              // Filter toggle
              _NeoBrutalistControlButton(
                icon: Icons.filter_list,
                onPressed: () => setState(() => _showFilters = !_showFilters),
                tooltip: 'Filters',
                backgroundColor: _showFilters
                    ? AppTheme.primary
                    : AppTheme.secondary,
                iconColor: _showFilters
                    ? Colors.white
                    : Theme.of(context).textTheme.bodyLarge?.color,
              ),
              const SizedBox(width: 12),
              // Selection mode toggle (when not in selection mode)
              if (!inSelectionMode)
                _NeoBrutalistControlButton(
                  icon: Icons.checklist_outlined,
                  onPressed: () =>
                      ref.read(closetSelectionProvider.notifier).clear(),
                  tooltip: 'Select items',
                ),
              // Clear selection (when in selection mode)
              if (inSelectionMode)
                _NeoBrutalistControlButton(
                  icon: Icons.close,
                  onPressed: () =>
                      ref.read(closetSelectionProvider.notifier).clear(),
                  tooltip: 'Clear selection',
                  backgroundColor: Colors.red.shade700,
                  iconColor: Colors.white,
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ===== Search Bar =====
  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: AppTheme.ink, width: 3),
          boxShadow: const [
            BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
          ],
        ),
        child: TextField(
          controller: _searchController,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: AppTheme.ink,
          ),
          decoration: InputDecoration(
            hintText: 'SEARCH ITEMS...',
            hintStyle: GoogleFonts.spaceGrotesk(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppTheme.ink.withValues(alpha: 0.4),
              letterSpacing: 1.2,
            ),
            prefixIcon: Icon(
              Icons.search,
              color: AppTheme.ink.withValues(alpha: 0.6),
            ),
            suffixIcon: _searchController.text.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      Icons.clear,
                      color: AppTheme.ink.withValues(alpha: 0.6),
                    ),
                    onPressed: () {
                      _searchController.clear();
                      ref
                          .read(closetFiltersProvider.notifier)
                          .setSearchQuery('');
                    },
                  )
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            isDense: true,
          ),
          onChanged: (value) {
            _debounceTimer?.cancel();
            _debounceTimer = Timer(const Duration(milliseconds: 300), () {
              ref.read(closetFiltersProvider.notifier).setSearchQuery(value);
            });
          },
          onTap: () {
            if (!_showFilters) setState(() => _showFilters = true);
          },
        ),
      ),
    );
  }

  // ===== Filter Chips =====
  Widget _buildFilterChips(ClosetFilterOptions options) {
    final filters = ref.watch(closetFiltersProvider);
    final hasActiveFilters = filters.hasActiveFilters;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Clear all button
          if (hasActiveFilters)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: TextButton.icon(
                onPressed: () =>
                    ref.read(closetFiltersProvider.notifier).clearFilters(),
                icon: Icon(
                  Icons.clear_all,
                  size: 16,
                  color: AppTheme.ink.withValues(alpha: 0.6),
                ),
                label: Text(
                  'CLEAR ALL FILTERS',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.ink.withValues(alpha: 0.6),
                    letterSpacing: 1,
                  ),
                ),
              ),
            ),

          // Category chips
          if (options.categories.isNotEmpty) ...[
            _buildChipGroup(
              label: 'CATEGORY',
              options: options.categories,
              selected: filters.categories,
              onToggle: (v) =>
                  ref.read(closetFiltersProvider.notifier).toggleCategory(v),
            ),
            const SizedBox(height: 16),
          ],

          // Color chips
          if (options.colors.isNotEmpty) ...[
            _buildChipGroup(
              label: 'COLOR',
              options: options.colors,
              selected: filters.colors,
              onToggle: (v) =>
                  ref.read(closetFiltersProvider.notifier).toggleColor(v),
            ),
            const SizedBox(height: 16),
          ],

          // Season chips
          if (options.seasons.isNotEmpty) ...[
            _buildChipGroup(
              label: 'SEASON',
              options: options.seasons,
              selected: filters.seasons,
              onToggle: (v) =>
                  ref.read(closetFiltersProvider.notifier).toggleSeason(v),
            ),
            const SizedBox(height: 16),
          ],

          // Fabric chips
          if (options.fabrics.isNotEmpty) ...[
            _buildChipGroup(
              label: 'FABRIC',
              options: options.fabrics,
              selected: filters.fabrics,
              onToggle: (v) =>
                  ref.read(closetFiltersProvider.notifier).toggleFabric(v),
            ),
            const SizedBox(height: 16),
          ],
        ], // <-- Properly closes `children: [`
      ), // <-- Closes `Column(`
    ); // <-- Closes `AnimatedContainer(`
  }

  Widget _buildChipGroup({
    required String label,
    required List<String> options,
    required List<String> selected,
    required ValueChanged<String> onToggle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.spaceGrotesk(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: AppTheme.ink.withValues(alpha: 0.6),
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: options.map((option) {
            final isSelected = selected.contains(option);
            return _FilterChip(
              label: option,
              selected: isSelected,
              onTap: () => onToggle(option),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildSortDropdown(ClosetSortBy currentSort) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'SORT BY',
          style: GoogleFonts.spaceGrotesk(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: AppTheme.ink.withValues(alpha: 0.6),
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: AppTheme.ink, width: 3),
          ),
          child: DropdownButtonFormField<ClosetSortBy>(
            initialValue: currentSort,
            onChanged: (value) =>
                ref.read(closetFiltersProvider.notifier).setSortBy(value!),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              border: InputBorder.none,
              filled: false,
            ),
            style: GoogleFonts.spaceGrotesk(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppTheme.ink,
            ),
            items: ClosetSortBy.values.map((sort) {
              return DropdownMenuItem(
                value: sort,
                child: Text(
                  _sortLabel(sort),
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.ink,
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  String _sortLabel(ClosetSortBy sort) {
    switch (sort) {
      case ClosetSortBy.newest:
        return 'NEWEST FIRST';
      case ClosetSortBy.oldest:
        return 'OLDEST FIRST';
      case ClosetSortBy.name:
        return 'NAME (A-Z)';
      case ClosetSortBy.color:
        return 'COLOR';
      case ClosetSortBy.season:
        return 'SEASON';
      case ClosetSortBy.custom:
        return 'CUSTOM ORDER';
    }
  }

  // ===== Selection Toolbar =====
  Widget _buildSelectionToolbar(int count) {
    final actions = ref.read(closetSelectionActionsProvider);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppTheme.ink, width: 3),
        boxShadow: const [BoxShadow(color: AppTheme.ink, offset: Offset(4, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$count ITEMS SELECTED',
            style: GoogleFonts.spaceGrotesk(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppTheme.ink,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: BrutalistButton(
                  text: 'DELETE',
                  backgroundColor: AppTheme.secondary,
                  textColor: Colors.white,
                  icon: Icons.delete_outline,
                  onPressed: () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        backgroundColor: AppTheme.canvas,
                        shape: const RoundedRectangleBorder(
                          side: BorderSide(color: AppTheme.ink, width: 3),
                        ),
                        title: Text(
                          'DELETE $count ITEMS?',
                          style: GoogleFonts.spaceGrotesk(
                            fontWeight: FontWeight.w900,
                            color: AppTheme.secondary,
                          ),
                        ),
                        content: Text(
                          'This action cannot be undone.',
                          style: GoogleFonts.plusJakartaSans(
                            color: AppTheme.ink,
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: Text(
                              'CANCEL',
                              style: GoogleFonts.spaceGrotesk(
                                fontWeight: FontWeight.bold,
                                color: AppTheme.ink.withValues(alpha: 0.6),
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: Text(
                              'DELETE',
                              style: GoogleFonts.spaceGrotesk(
                                fontWeight: FontWeight.bold,
                                color: AppTheme.secondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true) {
                      await actions.deleteSelected();
                    }
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: BrutalistButton(
                  text: 'EXPORT',
                  backgroundColor: AppTheme.primary,
                  textColor: Colors.white,
                  icon: Icons.download_outlined,
                  onPressed: () async {
                    await actions.exportSelected();
                    ref.read(closetSelectionProvider.notifier).clear();
                  },
                ),
              ),
              const SizedBox(width: 12),
              BrutalistButton(
                text: 'DONE',
                backgroundColor: AppTheme.canvas,
                textColor: AppTheme.ink,
                onPressed: () =>
                    ref.read(closetSelectionProvider.notifier).clear(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ===== Loading State =====
  Widget _buildLoadingSliver() {
    return SliverFillRemaining(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 40,
              height: 40,
              child: CircularProgressIndicator(
                color: AppTheme.ink,
                strokeWidth: 3,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'LOADING CLOSET...',
              style: GoogleFonts.spaceGrotesk(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Theme.of(
                  context,
                ).textTheme.bodyMedium?.color?.withValues(alpha: 0.6),
                letterSpacing: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===== Error State =====
  Widget _buildErrorSliver() {
    return SliverFillRemaining(
      child: EmptyStates.error(
        message:
            'We could not load your closet. '
            'Check your connection and try again.',
        onRetry: () => ref.invalidate(closetControllerProvider),
      ),
    );
  }

  // ===== Empty State =====
  Widget _buildEmptyStateSliver(bool inSelectionMode) {
    return SliverFillRemaining(
      child: EmptyStates.closetEmpty(onAddItem: () => context.go('/capture')),
    );
  }

  // ===== Grid =====
  Widget _buildGridSliver(List<ClothingItem> filtered, bool inSelectionMode) {
    final optimisticallyDeleted = ref.watch(optimisticallyDeletedIdsProvider);

    // Filter out items that have been optimistically deleted
    final visibleItems = filtered
        .where(
          (item) => item.id != null && !optimisticallyDeleted.contains(item.id),
        )
        .toList();

    if (visibleItems.isEmpty) {
      return SliverFillRemaining(
        child: EmptyStates.noItems(
          onAddItem: () {
            ref.read(closetFiltersProvider.notifier).clearFilters();
            setState(() => _showFilters = false);
          },
        ),
      );
    }

    return SliverPadding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        100 + MediaQuery.of(context).viewInsets.bottom,
      ),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
          childAspectRatio: 0.6,
        ),
        delegate: SliverChildBuilderDelegate((context, index) {
          final item = visibleItems[index];
          return _GridItem(item: item, inSelectionMode: inSelectionMode);
        }, childCount: visibleItems.length),
      ),
    );
  }

  // ===== FAB =====
  Widget? _buildFAB(
    AsyncValue<List<ClothingItem>> itemsAsync,
    bool inSelectionMode,
  ) {
    if (inSelectionMode) return null;

    return itemsAsync.maybeWhen(
      data: (inventory) => inventory.isNotEmpty
          ? FloatingActionButton(
              onPressed: () => context.go('/capture'),
              backgroundColor: AppTheme.primary,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
                side: BorderSide(color: AppTheme.ink, width: 3),
              ),
              elevation: 0,
              child: const Icon(Icons.add, color: Colors.white, size: 32),
            )
          : null,
      orElse: () => null,
    );
  }
}

// ===== Helper Widgets =====

class _NeoBrutalistControlButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;
  final Color? backgroundColor;
  final Color? iconColor;

  const _NeoBrutalistControlButton({
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.backgroundColor,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = backgroundColor ?? AppTheme.secondary;
    final icColor = iconColor ?? AppTheme.ink;

    Widget button = GestureDetector(
      onTapDown: (_) {},
      onTapUp: (_) => onPressed(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        transform: Matrix4.translationValues(0, 0, 0),
        decoration: BoxDecoration(
          color: bgColor,
          border: Border.all(color: AppTheme.ink, width: 3),
          boxShadow: const [
            BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
          ],
        ),
        width: 48,
        height: 48,
        child: Center(child: Icon(icon, color: icColor, size: 24)),
      ),
    );

    if (tooltip != null) {
      button = Tooltip(message: tooltip!, child: button);
    }

    return button;
  }
}

// ===== Custom Filter Chip =====
class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        transform: Matrix4.translationValues(0, 0, 0),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primary : AppTheme.canvas,
          border: Border.all(color: AppTheme.ink, width: 3),
          boxShadow: const [
            BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
          ],
        ),
        child: Text(
          label.toUpperCase(),
          style: GoogleFonts.spaceGrotesk(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: selected ? Colors.white : AppTheme.ink,
            letterSpacing: 0.8,
          ),
        ),
      ),
    );
  }
}

// ===== Edit Dialog =====

class _EditItemDialog extends StatefulWidget {
  final TextEditingController categoryController;
  final TextEditingController colorController;
  final TextEditingController fabricController;
  final TextEditingController seasonController;
  final ClothingItem item;
  final WidgetRef ref;

  const _EditItemDialog({
    required this.categoryController,
    required this.colorController,
    required this.fabricController,
    required this.seasonController,
    required this.item,
    required this.ref,
  });

  @override
  State<_EditItemDialog> createState() => _EditItemDialogState();
}

class _EditItemDialogState extends State<_EditItemDialog> {
  bool _isSaving = false;

  @override
  void dispose() {
    widget.categoryController.dispose();
    widget.colorController.dispose();
    widget.fabricController.dispose();
    widget.seasonController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;

    final category = widget.categoryController.text.trim();
    final color = widget.colorController.text.trim();
    final fabric = widget.fabricController.text.trim();
    final season = widget.seasonController.text.trim();

    if (widget.item.id == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Cannot save item: missing ID'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.of(context).pop();
      }
      return;
    }

    setState(() => _isSaving = true);

    try {
      final isGuest = isGuestUser(Supabase.instance.client.auth.currentUser);

      if (isGuest) {
        final updated = await GuestClosetService.update(
          widget.item.id!,
          category: category,
          color: color,
          fabric: fabric,
          season: season,
        );
        if (!updated) {
          throw StateError('Guest item no longer exists');
        }
      } else {
        await Supabase.instance.client
            .from('clothing_items')
            .update({
              'category': category,
              'color': color,
              'fabric': fabric,
              'season': season,
            })
            .eq('id', widget.item.id!);
      }

      if (!mounted) return;

      widget.ref.invalidate(closetControllerProvider);
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to save: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.canvas,
      shape: const RoundedRectangleBorder(
        side: BorderSide(color: AppTheme.ink, width: 3),
        borderRadius: BorderRadius.zero,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.primary,
                border: Border.all(color: AppTheme.ink, width: 3),
                boxShadow: const [
                  BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
                ],
              ),
              child: Text(
                'EDIT ITEM',
                style: GoogleFonts.spaceGrotesk(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 24),
            _buildDialogField(context, 'Category', widget.categoryController),
            const SizedBox(height: 16),
            _buildDialogField(context, 'Color', widget.colorController),
            const SizedBox(height: 16),
            _buildDialogField(context, 'Fabric', widget.fabricController),
            const SizedBox(height: 16),
            _buildDialogField(context, 'Season', widget.seasonController),
            const SizedBox(height: 24),
            Opacity(
              opacity: _isSaving ? 0.7 : 1.0,
              child: BrutalistButton(
                text: _isSaving ? 'SAVING...' : 'SAVE CHANGES',
                backgroundColor: AppTheme.primary,
                textColor: Colors.white,
                icon: _isSaving ? null : Icons.check,
                onPressed: _isSaving ? () {} : _save,
              ),
            ),
            if (_isSaving)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.ink,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ===== Grid Item Widget (extracted for const optimization and .select()) =====

class _GridItem extends ConsumerWidget {
  final ClothingItem item;
  final bool inSelectionMode;

  const _GridItem({required this.item, required this.inSelectionMode});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Use .select() to only rebuild this item when its selection state changes
    final isSelected =
        inSelectionMode &&
        ref.watch(closetSelectionProvider.select((s) => s.contains(item.id)));

    final displayName = [
      item.category,
      item.color,
    ].where((s) => s != null && s.isNotEmpty).join(' ').toUpperCase();
    final categoryTag = (item.category ?? 'ITEM').toUpperCase();

    final borderColor = inSelectionMode && isSelected
        ? Colors.red.shade700
        : AppTheme.ink;
    final borderWidth = inSelectionMode && isSelected ? 4.0 : 3.0;
    final shadowColor = inSelectionMode && isSelected
        ? Colors.red
        : AppTheme.ink;

    return RepaintBoundary(
      child: Dismissible(
        key: Key(item.id ?? UniqueKey().toString()),
        direction: DismissDirection.endToStart,
        background: Container(
          color: Colors.red.shade700,
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          child: const Icon(Icons.delete, color: Colors.white, size: 28),
        ),
        confirmDismiss: (direction) async {
          return await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              backgroundColor: AppTheme.canvas,
              shape: const RoundedRectangleBorder(
                side: BorderSide(color: AppTheme.ink, width: 3),
                borderRadius: BorderRadius.zero,
              ),
              title: Text(
                'DELETE ITEM?',
                style: GoogleFonts.spaceGrotesk(
                  fontWeight: FontWeight.w900,
                  color: AppTheme.secondary,
                ),
              ),
              content: Text(
                'This action cannot be undone.',
                style: GoogleFonts.plusJakartaSans(color: AppTheme.ink),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(
                    'CANCEL',
                    style: GoogleFonts.spaceGrotesk(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.ink.withValues(alpha: 0.6),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(
                    'DELETE',
                    style: GoogleFonts.spaceGrotesk(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.secondary,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
        onDismissed: (direction) {
          if (item.id != null) {
            // 1. Optimistically remove from UI
            final currentDeleted = ref.read(optimisticallyDeletedIdsProvider);
            ref.read(optimisticallyDeletedIdsProvider.notifier).state = {
              ...currentDeleted,
              item.id!,
            };

            // 2. Trigger backend deletion
            ref.read(closetSelectionActionsProvider).deleteSelected([item.id!]);
          }
        },
        child: Stack(
          children: [
            GestureDetector(
              onTap: inSelectionMode
                  ? () {
                      ref
                          .read(closetSelectionProvider.notifier)
                          .toggle(item.id!);
                    }
                  : () => _showEditDialogStatic(context, item, ref),
              onLongPress: !inSelectionMode
                  ? () {
                      ref
                          .read(closetSelectionProvider.notifier)
                          .toggle(item.id!);
                    }
                  : null,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: borderColor, width: borderWidth),
                  boxShadow: [
                    BoxShadow(color: shadowColor, offset: const Offset(4, 4)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Top Half: Image
                    Expanded(
                      flex: 3,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (item.imagePath != null &&
                              item.imagePath!.isNotEmpty)
                            ClothingImage(
                              path: item.imagePath,
                              fit: BoxFit.cover,
                              placeholder: const Center(
                                child: CircularProgressIndicator(
                                  color: AppTheme.ink,
                                ),
                              ),
                              errorWidget: const Icon(
                                Icons.broken_image_outlined,
                                color: AppTheme.ink,
                              ),
                            )
                          else
                            Container(
                              color: AppTheme.canvas,
                              child: const Icon(
                                Icons.image_not_supported,
                                color: AppTheme.ink,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Divider(height: 3, thickness: 3, color: AppTheme.ink),
                    // Bottom Half: Details
                    Expanded(
                      flex: 2,
                      child: Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    displayName.isEmpty
                                        ? 'CLOTHING ITEM'
                                        : displayName,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.spaceGrotesk(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.ink,
                                      height: 1.1,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.secondary,
                                    border: Border.all(
                                      color: AppTheme.ink,
                                      width: 2,
                                    ),
                                  ),
                                  child: Text(
                                    categoryTag,
                                    style: GoogleFonts.spaceGrotesk(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Selection checkbox overlay
            if (inSelectionMode)
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: isSelected ? Colors.red.shade700 : Colors.white,
                    border: Border.all(
                      color: isSelected ? Colors.red.shade700 : AppTheme.ink,
                      width: 3,
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: isSelected
                      ? const Icon(Icons.check, color: Colors.white, size: 16)
                      : null,
                ),
              ),
          ], // <-- Closes Stack children
        ), // <-- Closes Stack(
      ), // <-- Closes Dismissible(
    ); // <-- Closes RepaintBoundary(
  }

  // Static helper to show edit dialog (avoids capturing context in widget)
  static void _showEditDialogStatic(
    BuildContext context,
    ClothingItem item,
    WidgetRef ref,
  ) {
    final categoryController = TextEditingController(text: item.category ?? '');
    final colorController = TextEditingController(text: item.color ?? '');
    final fabricController = TextEditingController(text: item.fabric ?? '');
    final seasonController = TextEditingController(text: item.season ?? '');

    showDialog(
      context: context,
      builder: (ctx) {
        return _EditItemDialog(
          categoryController: categoryController,
          colorController: colorController,
          fabricController: fabricController,
          seasonController: seasonController,
          item: item,
          ref: ref,
        );
      },
    );
  }
}

Widget _buildDialogField(
  BuildContext context,
  String label,
  TextEditingController controller,
) {
  return Container(
    decoration: BoxDecoration(
      border: Border.all(color: AppTheme.ink, width: 2),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    child: TextField(
      controller: controller,
      style: GoogleFonts.plusJakartaSans(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: AppTheme.ink,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.spaceGrotesk(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: AppTheme.ink.withValues(alpha: 0.6),
          letterSpacing: 0.8,
        ),
        border: InputBorder.none,
        isDense: true,
      ),
    ),
  );
}
