import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/user_profile.dart';
import '../utils/app_logger.dart';

/// Id of the signed-in user, or `null` when signed out.
///
/// Seeded **synchronously** from `auth.currentUser` because
/// `onAuthStateChange` replays its latest event to new listeners but delivers
/// it asynchronously — a stream-only implementation would expose `null` for a
/// frame and make dependent providers flicker between signed-in/out.
///
/// `tokenRefreshed` events re-emit the same id; assigning an equal value does
/// not notify listeners, so hourly token refreshes do not invalidate
/// user-scoped providers.
final authUserIdProvider = NotifierProvider<AuthUserIdNotifier, String?>(
  AuthUserIdNotifier.new,
);

class AuthUserIdNotifier extends Notifier<String?> {
  @override
  String? build() {
    final auth = Supabase.instance.client.auth;
    final subscription = auth.onAuthStateChange.listen(
      (_) {
        state = auth.currentUser?.id;
      },
      // Failed token refreshes (offline) are stream errors, not sign-outs.
      // Keep the current uid so the closet does not flash empty.
      onError: (Object error, StackTrace stack) {
        AppLogger.warn('auth', 'auth stream error; uid unchanged', error);
      },
    );
    ref.onDispose(subscription.cancel);
    return auth.currentUser?.id;
  }
}

/// Fetches the user's profile metadata from Supabase.
///
/// Profile data is progressive and optional: a failed fetch is treated as an
/// empty profile so onboarding/edit screens keep rendering instead of throwing
/// (reading `AsyncValue.value` on an error state rethrows).
final userProfileProvider = FutureProvider.autoDispose<UserProfile?>((ref) async {
  final userId = ref.watch(authUserIdProvider);
  if (userId == null) return null;

  try {
    final response = await Supabase.instance.client
        .from('profiles')
        .select('metadata')
        .eq('id', userId)
        .single();

    return UserProfile.fromMetadataMap(
      response['metadata'] as Map<String, dynamic>?,
    );
  } catch (e) {
    AppLogger.warn('profile', 'profile fetch failed; treating as empty', e);
    return null;
  }
});

/// Notifier for saving user profile metadata to Supabase.
final userProfileNotifierProvider = NotifierProvider<UserProfileNotifier, void>(
  UserProfileNotifier.new,
);

class UserProfileNotifier extends Notifier<void> {
  @override
  void build() {}

  Future<void> save(UserProfile profile) async {
    final auth = Supabase.instance.client.auth;
    final userId = auth.currentUser?.id;
    if (userId == null) return;

    await Supabase.instance.client
        .from('profiles')
        .update({'metadata': profile.toMetadataMap()})
        .eq('id', userId);

    ref.invalidate(userProfileProvider);
  }
}
