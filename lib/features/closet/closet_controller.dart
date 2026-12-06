import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models/clothing_item.dart';
import '../../core/providers/auth_providers.dart';
import '../../core/services/closet_cache_service.dart';
import '../../core/services/guest_closet_service.dart';

final closetControllerProvider = FutureProvider<List<ClothingItem>>((
  ref,
) async {
  final userId = ref.watch(authUserIdProvider);
  if (userId == null) {
    throw StateError('Not signed in');
  }

  // Guests keep their closet entirely on-device: no rows, no storage objects.
  if (isGuestUser(Supabase.instance.client.auth.currentUser)) {
    return GuestClosetService.load();
  }

  try {
    final response = await Supabase.instance.client
        .from('clothing_items')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false);

    final items = (response as List<dynamic>)
        .map((row) => ClothingItem.fromMap(row as Map<String, dynamic>))
        .toList();

    if (items.isEmpty) {
      final cached = await ClosetCacheService.load(userId);
      if (cached != null && cached.isNotEmpty) {
        await ClosetCacheService.save(userId, cached);
        return cached;
      }
    }

    await ClosetCacheService.save(userId, items);
    return items;
  } catch (_) {
    // Fallback to this user's local cache if Supabase is unavailable.
    final cached = await ClosetCacheService.load(userId);
    if (cached != null && cached.isNotEmpty) return cached;
    rethrow;
  }
});
