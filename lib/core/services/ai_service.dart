import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/clothing_item.dart';
import '../models/weather.dart';

/// User-facing copy for transport failures (offline start, connection reset).
///
/// Deliberately constant: the raw exception must never reach the UI.
const _networkErrorMessage =
    'Network connection lost. Please check your internet.';

/// True when [error] is a transport failure (offline, connection reset,
/// timeout) rather than a server-side problem.
///
/// Implemented by type/name so this file does not import `dart:io`, which
/// would break web builds.
bool isNetworkError(Object error) {
  if (error is AuthRetryableFetchException) return true;
  if (error is http.ClientException) return true;
  final name = error.runtimeType.toString();
  return name.contains('SocketException') ||
      name.contains('HandshakeException') ||
      name.contains('TimeoutException');
}

class AIQuota {
  final String plan;
  final int used;
  final int dailyLimit;
  final int remaining;

  const AIQuota({
    required this.plan,
    required this.used,
    required this.dailyLimit,
    required this.remaining,
  });

  bool get isPro => plan == 'pro';
  bool get canAsk => remaining > 0;

  static const AIQuota fallback = AIQuota(
    plan: 'free',
    used: 0,
    dailyLimit: 5,
    remaining: 5,
  );

  factory AIQuota.fromMap(Map<String, dynamic> map) {
    int readInt(String key, int fallbackValue) {
      final value = map[key];
      if (value is int) return value;
      return int.tryParse(value?.toString() ?? '') ?? fallbackValue;
    }

    final limit = readInt('daily_limit', readInt('limit', 5));
    final used = readInt('used', 0);
    return AIQuota(
      plan: (map['plan'] as String?) ?? 'free',
      used: used,
      dailyLimit: limit,
      remaining: readInt(
        'remaining',
        (limit - used).clamp(0, limit),
      ),
    );
  }
}

class AIQuotaExceededException implements Exception {
  final AIQuota quota;

  const AIQuotaExceededException(this.quota);

  @override
  String toString() => 'Daily AI limit reached';
}

class AIServiceException implements Exception {
  final String message;
  final int? statusCode;

  const AIServiceException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class AISuggestion {
  final String text;
  final List<int> itemIndices;
  final AIQuota? quota;

  const AISuggestion({
    required this.text,
    this.itemIndices = const [],
    this.quota,
  });

  factory AISuggestion.fromRaw(String raw) {
    final parsed = _tryParseJson(raw);
    if (parsed != null) return parsed;

    final extracted = _tryExtractJson(raw);
    if (extracted != null) return extracted;

    return AISuggestion(text: raw);
  }

  static AISuggestion? _tryParseJson(String raw) {
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final text = json['text'] as String?;
      if (text == null || text.isEmpty) return null;
      final items = (json['items'] as List<dynamic>?)
              ?.map((e) => e is int ? e : int.tryParse(e.toString()))
              .whereType<int>()
              .toList() ??
          [];
      return AISuggestion(text: text, itemIndices: items);
    } catch (_) {
      return null;
    }
  }

  static AISuggestion? _tryExtractJson(String raw) {
    final start = raw.indexOf('{');
    final end = raw.lastIndexOf('}');
    if (start == -1 || end == -1 || end <= start) return null;
    return _tryParseJson(raw.substring(start, end + 1));
  }
}

class ProRedemptionResult {
  final String plan;
  final DateTime? expiresAt;

  const ProRedemptionResult({required this.plan, this.expiresAt});
}

/// Tags produced by the `ai-tag` edge function.
class ClothingTags {
  final String category;
  final String color;
  final String fabric;
  final String season;

  const ClothingTags({
    required this.category,
    required this.color,
    required this.fabric,
    required this.season,
  });

  static const ClothingTags empty = ClothingTags(
    category: '',
    color: '',
    fabric: '',
    season: '',
  );

  bool get isEmpty =>
      category.isEmpty && color.isEmpty && fabric.isEmpty && season.isEmpty;

  factory ClothingTags.fromMap(Map<String, dynamic> map) {
    String read(String key) => (map[key]?.toString() ?? '').trim();
    return ClothingTags(
      category: read('category'),
      color: read('color'),
      fabric: read('fabric'),
      season: read('season'),
    );
  }
}

class AIService {
  Future<AIQuota> getQuota() async {
    try {
      final response =
          await Supabase.instance.client.rpc<dynamic>('get_ai_quota');
      if (response is List && response.isNotEmpty) {
        final row = response.first;
        if (row is Map) {
          return AIQuota.fromMap(Map<String, dynamic>.from(row));
        }
      }
      return AIQuota.fallback;
    } on AuthRetryableFetchException {
      throw const AIServiceException(_networkErrorMessage);
    } catch (e) {
      if (isNetworkError(e)) {
        throw const AIServiceException(_networkErrorMessage);
      }
      throw const AIServiceException(
        'Could not load your AI usage. Please try again.',
      );
    }
  }

  Future<AISuggestion> getSuggestion({
    required String userPrompt,
    required List<ClothingItem> items,
    WeatherSnapshot? weather,
  }) async {
    try {
      final body = <String, dynamic>{
        'userPrompt': userPrompt,
        'items': items
            .map((e) => {
                  'category': e.category,
                  'color': e.color,
                  'fabric': e.fabric,
                  'season': e.season,
                })
            .toList(),
      };

      if (weather != null) {
        body['weather'] = {
          'city': weather.city.name,
          'tempC': weather.tempC,
          'condition': weather.condition,
        };
      }

      final response = await Supabase.instance.client.functions.invoke(
        'ai-suggest',
        body: body,
      );

      final data = Map<String, dynamic>.from(
        response.data as Map,
      );
      final text = data['text'] as String?;
      if (text == null || text.isEmpty) {
        throw const AIServiceException(
          'The stylist returned an empty response. Please try again.',
        );
      }

      final rawItems = (data['items'] as List<dynamic>?) ?? const [];
      final indices = rawItems
          .map((e) => e is int ? e : int.tryParse(e.toString()))
          .whereType<int>()
          .where((i) => i >= 0 && i < items.length)
          .toList();

      final rawQuota = data['quota'];
      final quota = rawQuota is Map
          ? AIQuota.fromMap(Map<String, dynamic>.from(rawQuota))
          : null;

      return AISuggestion(
        text: text,
        itemIndices: indices,
        quota: quota,
      );
    } on FunctionException catch (e) {
      if (e.status == 429) {
        throw AIQuotaExceededException(_quotaFromError(e.details));
      }
      throw AIServiceException(
        _messageForStatus(e.status),
        statusCode: e.status,
      );
    } on AIServiceException {
      rethrow;
    } on AuthRetryableFetchException {
      throw const AIServiceException(_networkErrorMessage);
    } catch (e) {
      if (isNetworkError(e)) {
        throw const AIServiceException(_networkErrorMessage);
      }
      throw const AIServiceException(
        'Could not reach the stylist. Check your connection and try again.',
      );
    }
  }

  /// Sends a small image to the `ai-tag` edge function and returns the tags.
  ///
  /// Tagging is best-effort: the caller should fall back to manual tags when
  /// this throws.
  Future<ClothingTags> tagClothing({
    required Uint8List imageBytes,
    String mimeType = 'image/jpeg',
  }) async {
    try {
      final response = await Supabase.instance.client.functions.invoke(
        'ai-tag',
        body: {
          'imageBase64': base64Encode(imageBytes),
          'mimeType': mimeType,
        },
      );

      final data = Map<String, dynamic>.from(response.data as Map);
      final rawTags = data['tags'];
      if (rawTags is! Map) {
        throw const AIServiceException(
          'The tagger returned an unexpected response. Add tags manually.',
        );
      }

      final tags = ClothingTags.fromMap(
        Map<String, dynamic>.from(rawTags),
      );
      if (tags.isEmpty) {
        throw const AIServiceException(
          'No tags were detected. Add them manually.',
        );
      }
      return tags;
    } on FunctionException catch (e) {
      if (e.status == 429) {
        throw AIServiceException(
          'Daily auto-tag limit reached. Add tags manually.',
          statusCode: e.status,
        );
      }
      throw AIServiceException(
        _messageForTagStatus(e.status),
        statusCode: e.status,
      );
    } on AIServiceException {
      rethrow;
    } catch (_) {
      throw const AIServiceException(
        'Could not auto-tag this image. Add tags manually.',
      );
    }
  }

  /// Creates a Stripe Checkout URL for the signed-in user.
  Future<String> createCheckoutUrl({String plan = 'pro_monthly'}) async {
    try {
      final response = await Supabase.instance.client.functions.invoke(
        'stripe-checkout',
        body: {'plan': plan},
      );
      final data = Map<String, dynamic>.from(response.data as Map);
      final url = data['url'] as String?;
      if (url == null || url.isEmpty) {
        throw const AIServiceException('Could not start checkout.');
      }
      return url;
    } on FunctionException catch (e) {
      throw AIServiceException(
        _messageForBillingStatus(e.status),
        statusCode: e.status,
      );
    } on AIServiceException {
      rethrow;
    } catch (_) {
      throw const AIServiceException(
        'Could not start checkout. Please try again.',
      );
    }
  }

  /// Creates a Stripe Customer Portal URL for managing a subscription.
  Future<String> createPortalUrl() async {
    try {
      final response = await Supabase.instance.client.functions.invoke(
        'stripe-portal',
      );
      final data = Map<String, dynamic>.from(response.data as Map);
      final url = data['url'] as String?;
      if (url == null || url.isEmpty) {
        throw const AIServiceException('No billing account found.');
      }
      return url;
    } on FunctionException catch (e) {
      throw AIServiceException(
        _messageForBillingStatus(e.status),
        statusCode: e.status,
      );
    } on AIServiceException {
      rethrow;
    } catch (_) {
      throw const AIServiceException(
        'Could not open subscription management. Please try again.',
      );
    }
  }

  Future<ProRedemptionResult> redeemProCode(String code) async {
    try {
      final response = await Supabase.instance.client.rpc<dynamic>(
        'redeem_pro_code',
        params: {'p_code': code},
      );

      Map<String, dynamic>? row;
      if (response is List && response.isNotEmpty && response.first is Map) {
        row = Map<String, dynamic>.from(response.first as Map);
      } else if (response is Map) {
        row = Map<String, dynamic>.from(response);
      }

      final expiresRaw = row?['plan_expires_at'];
      return ProRedemptionResult(
        plan: (row?['plan'] as String?) ?? 'pro',
        expiresAt:
            expiresRaw is String ? DateTime.tryParse(expiresRaw) : null,
      );
    } on PostgrestException catch (e) {
      throw AIServiceException(_messageForRedeemError(e.message));
    } catch (_) {
      throw const AIServiceException(
        'Could not redeem that code. Please try again.',
      );
    }
  }

  static String _messageForRedeemError(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('already redeemed')) {
      return 'You already redeemed this code.';
    }
    if (lower.contains('invalid or expired')) {
      return 'That code is invalid or has expired.';
    }
    if (lower.contains('invalid code')) {
      return 'Please enter a valid code.';
    }
    if (lower.contains('not authenticated')) {
      return 'Your session expired. Please sign in again.';
    }
    return 'Could not redeem that code. Please try again.';
  }

  static AIQuota _quotaFromError(dynamic details) {
    Map<String, dynamic>? map;
    if (details is Map) {
      map = Map<String, dynamic>.from(details);
    } else if (details is String && details.isNotEmpty) {
      try {
        final decoded = jsonDecode(details);
        if (decoded is Map) {
          map = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        // Fall through to the conservative limit below.
      }
    }

    final limit = AIQuota.fallback.dailyLimit;
    return AIQuota(
      plan: (map?['plan'] as String?) ?? 'free',
      used: (map?['used'] as num?)?.toInt() ?? limit,
      dailyLimit: (map?['limit'] as num?)?.toInt() ?? limit,
      remaining: 0,
    );
  }

  static String _messageForStatus(int status) {
    if (status == 401 || status == 403) {
      return 'Your session expired. Please sign in again.';
    }
    if (status == 503) {
      return 'AI usage is temporarily unavailable. Please retry.';
    }
    if (status == 502) {
      return 'The stylist is temporarily unavailable. Please try again.';
    }
    return 'The stylist could not respond right now. Please try again.';
  }

  static String _messageForTagStatus(int status) {
    if (status == 401 || status == 403) {
      return 'Your session expired. Please sign in again.';
    }
    if (status == 502) {
      return 'Auto-tag is temporarily unavailable. Add tags manually.';
    }
    if (status == 503) {
      return 'Auto-tag is busy right now. Add tags manually.';
    }
    return 'Auto-tag is unavailable. Add tags manually.';
  }

  static String _messageForBillingStatus(int status) {
    if (status == 401 || status == 403) {
      return 'Your session expired. Please sign in again.';
    }
    if (status == 503) {
      return 'Billing is not configured yet. Please try again later.';
    }
    return 'Billing is temporarily unavailable. Please try again.';
  }
}
