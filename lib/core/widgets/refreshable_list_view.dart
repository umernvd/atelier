import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../theme/theme.dart';

/// Wrapper widget that adds pull-to-refresh to any scrollable child
class RefreshableListView extends ConsumerWidget {
  final Future<void> Function() onRefresh;
  final Widget child;
  final bool enabled;
  final ScrollController? controller;

  const RefreshableListView({
    super.key,
    required this.onRefresh,
    required this.child,
    this.enabled = true,
    this.controller,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!enabled) return child;

    return RefreshIndicator(
      onRefresh: onRefresh,
      color: AppTheme.primary,
      backgroundColor: Colors.white,
      strokeWidth: 3,
      displacement: 40,
      child: child,
    );
  }
}

/// Specialized version for GridView
class RefreshableGridView extends ConsumerWidget {
  final Future<void> Function() onRefresh;
  final Widget child;
  final bool enabled;

  const RefreshableGridView({
    super.key,
    required this.onRefresh,
    required this.child,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!enabled) return child;

    return RefreshIndicator(
      onRefresh: onRefresh,
      color: AppTheme.primary,
      backgroundColor: Colors.white,
      strokeWidth: 3,
      displacement: 40,
      child: child,
    );
  }
}

/// Specialized version for SliverList/SliverGrid in CustomScrollView
class RefreshableSliverView extends ConsumerWidget {
  final Future<void> Function() onRefresh;
  final Widget child;
  final bool enabled;

  const RefreshableSliverView({
    super.key,
    required this.onRefresh,
    required this.child,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!enabled) return child;

    return RefreshIndicator(
      onRefresh: onRefresh,
      color: AppTheme.primary,
      backgroundColor: Colors.white,
      strokeWidth: 3,
      displacement: 40,
      child: child,
    );
  }
}