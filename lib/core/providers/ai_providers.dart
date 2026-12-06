import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/ai_service.dart';

final aiServiceProvider = Provider<AIService>((ref) => AIService());

/// Today's quota for the signed-in user. Auto-disposes with the screen.
///
/// This provider is allowed to fail so the quota bar can show its connection
/// banner with a RETRY action. Every consumer is crash-safe: Style Me renders
/// it through `.when(data/loading/error)` and reads `.valueOrNull` for the
/// send pre-check; Profile, Settings and Pro use `.valueOrNull ?? fallback`.
/// The server enforces the real limit regardless of what the client shows.
final aiQuotaProvider = FutureProvider.autoDispose<AIQuota>((ref) async {
  return ref.read(aiServiceProvider).getQuota();
});
