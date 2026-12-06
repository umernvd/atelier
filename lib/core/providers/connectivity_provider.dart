import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Stream of connectivity changes
final connectivityProvider = StreamProvider<ConnectivityResult>((ref) {
  return Connectivity().onConnectivityChanged.map((list) => list.first);
});

/// Whether device is currently online
final isOnlineProvider = Provider.autoDispose<bool>((ref) {
  final asyncResult = ref.watch(connectivityProvider);
  return asyncResult.when(
    data: (result) => result != ConnectivityResult.none,
    loading: () => true, // Assume online while loading
    error: (_, _) => false,
  );
});

/// Pending mutations queued while offline
class PendingMutation {
  final String type; // 'save_item', 'tag_item', 'delete_item', 'log_wear'
  final Map<String, dynamic> payload;
  final DateTime queuedAt;

  const PendingMutation({
    required this.type,
    required this.payload,
    required this.queuedAt,
  });

  PendingMutation copyWith({
    String? type,
    Map<String, dynamic>? payload,
    DateTime? queuedAt,
  }) {
    return PendingMutation(
      type: type ?? this.type,
      payload: payload ?? this.payload,
      queuedAt: queuedAt ?? this.queuedAt,
    );
  }
}

/// Notifier for pending mutations
class PendingMutationsNotifier extends Notifier<List<PendingMutation>> {
  @override
  List<PendingMutation> build() => [];

  void add(PendingMutation mutation) {
    state = [...state, mutation];
  }

  void remove(PendingMutation mutation) {
    state = state.where((m) => m != mutation).toList();
  }

  void clear() {
    state = [];
  }

  void replaceAll(List<PendingMutation> mutations) {
    state = mutations;
  }
}

final pendingMutationsProvider = NotifierProvider<PendingMutationsNotifier, List<PendingMutation>>(
  PendingMutationsNotifier.new,
);

/// Helper to execute mutations with offline queue support
class MutationQueue {
  final Ref _ref;
  MutationQueue(this._ref);

  /// Execute a mutation, queueing if offline
  Future<T> execute<T>(
    Future<T> Function() mutation, {
    required PendingMutation queueItem,
  }) async {
    final isOnline = _ref.read(isOnlineProvider);
    if (!isOnline) {
      _ref.read(pendingMutationsProvider.notifier).add(queueItem);
      throw OfflineException('Queued for when online');
    }

    try {
      return await mutation();
    } catch (e) {
      // If network error, queue for retry
      if (e is NetworkException || e.toString().contains('network')) {
        _ref.read(pendingMutationsProvider.notifier).add(queueItem);
      }
      rethrow;
    }
  }

  /// Replay all pending mutations
  Future<void> replayPending() async {
    final pending = List<PendingMutation>.from(_ref.read(pendingMutationsProvider));
    if (pending.isEmpty) return;

    final remaining = <PendingMutation>[];

    for (final mutation in pending) {
      try {
        await _replayMutation(mutation);
      } catch (_) {
        // Keep failed mutations for next retry
        remaining.add(mutation);
      }
    }

    _ref.read(pendingMutationsProvider.notifier).replaceAll(remaining);
  }

  Future<void> _replayMutation(PendingMutation mutation) async {
    final client = Supabase.instance.client;
    switch (mutation.type) {
      case 'save_item':
        await client.from('clothing_items').upsert(mutation.payload);
        break;
      case 'tag_item':
        await client
            .from('clothing_items')
            .update(mutation.payload)
            .eq('id', mutation.payload['id']);
        break;
      case 'delete_item':
        await client
            .from('clothing_items')
            .delete()
            .eq('id', mutation.payload['id']);
        break;
      case 'log_wear':
        await client.from('wear_logs').upsert(mutation.payload);
        break;
    }
  }
}

/// Provider for mutation queue helper
final mutationQueueProvider = Provider<MutationQueue>((ref) => MutationQueue(ref));

/// Auto-replay mutations when coming back online - separate provider to avoid cycles
final connectivityListenerProvider = Provider<void>((ref) {
  ref.listen<AsyncValue<ConnectivityResult>>(connectivityProvider, (prev, next) {
    if (next is AsyncData<ConnectivityResult> && next.value != ConnectivityResult.none) {
      // Came back online - replay pending mutations
      ref.read(mutationQueueProvider).replayPending();
    }
  });
});

/// Exception thrown when mutation is queued offline
class OfflineException implements Exception {
  final String message;
  const OfflineException(this.message);

  @override
  String toString() => 'OfflineException: $message';
}

/// Network exception marker
class NetworkException implements Exception {
  final String message;
  const NetworkException(this.message);

  @override
  String toString() => 'NetworkException: $message';
}