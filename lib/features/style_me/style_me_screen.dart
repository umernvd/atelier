import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models/clothing_item.dart';
import '../../core/providers/ai_providers.dart';
import '../../core/providers/weather_providers.dart';
import '../../core/services/ai_service.dart';
import '../../core/services/guest_closet_service.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/clothing_image.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/refreshable_list_view.dart';
import '../closet/closet_controller.dart';

class _ChatMessage {
  final String userPrompt;
  final AISuggestion suggestion;
  final bool isError;

  const _ChatMessage({
    required this.userPrompt,
    required this.suggestion,
    this.isError = false,
  });
}

class StyleMeScreen extends ConsumerStatefulWidget {
  const StyleMeScreen({super.key});

  @override
  ConsumerState<StyleMeScreen> createState() => _StyleMeScreenState();
}

class _StyleMeScreenState extends ConsumerState<StyleMeScreen> {
  final _messages = <_ChatMessage>[];
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  bool _isLoading = false;

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final prompt = _textController.text.trim();
    if (prompt.isEmpty || _isLoading) return;

    if (isGuestUser(Supabase.instance.client.auth.currentUser)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Create an account to use the AI stylist.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final quota = ref.read(aiQuotaProvider).valueOrNull;
    if (quota != null && !quota.canAsk) {
      _showLimitMessage();
      return;
    }

    setState(() => _isLoading = true);
    _textController.clear();

    try {
      final items = ref.read(closetControllerProvider).asData?.value ?? [];
      final weather = ref.read(weatherProvider).asData?.value;
      final service = ref.read(aiServiceProvider);
      final suggestion = await service.getSuggestion(
        userPrompt: prompt,
        items: items,
        weather: weather,
      );
      if (!mounted) return;
      setState(() {
        _messages.add(_ChatMessage(userPrompt: prompt, suggestion: suggestion));
        _isLoading = false;
      });
      ref.invalidate(aiQuotaProvider);
      _scrollToBottom();
    } on AIQuotaExceededException catch (e) {
      if (!mounted) return;
      ref.invalidate(aiQuotaProvider);
      setState(() {
        _messages.add(
          _ChatMessage(
            userPrompt: prompt,
            suggestion: AISuggestion(
              text:
                  'You have used all ${e.quota.dailyLimit} AI suggestions for today. '
                  'Your limit refreshes tomorrow.',
            ),
            isError: true,
          ),
        );
        _isLoading = false;
      });
    } on AIServiceException catch (e) {
      if (!mounted) return;
      // A failed call may still have consumed quota server-side; refresh it.
      ref.invalidate(aiQuotaProvider);
      setState(() {
        _messages.add(
          _ChatMessage(
            userPrompt: prompt,
            suggestion: AISuggestion(text: e.message),
            isError: true,
          ),
        );
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      ref.invalidate(aiQuotaProvider);
      setState(() {
        _messages.add(
          _ChatMessage(
            userPrompt: prompt,
            suggestion: AISuggestion(
              text: isNetworkError(e)
                  ? 'Network error: Please check your connection.'
                  : 'Could not reach the stylist. Please try again.',
            ),
            isError: true,
          ),
        );
        _isLoading = false;
      });
    }
  }

  void _showLimitMessage() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Daily AI limit reached. Your limit refreshes tomorrow.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final itemsAsync = ref.watch(closetControllerProvider);

    return Scaffold(
      backgroundColor: AppTheme.canvas,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: RefreshableListView(
          onRefresh: () async {
            ref.invalidate(closetControllerProvider);
            ref.invalidate(aiQuotaProvider);
          },
          child: itemsAsync.when(
            loading: () => const Center(
              child: CircularProgressIndicator(color: AppTheme.ink),
            ),
            error: (error, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.cloud_off,
                      size: 48,
                      color: AppTheme.secondary,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Cannot load your closet.\nPlease check your connection.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 16,
                        color: AppTheme.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            data: (List<ClothingItem> items) => Column(
              children: [
                _buildQuotaBar(),
                Expanded(
                  child: _messages.isEmpty
                      ? _buildEmptyState()
                      : _buildMessageList(items),
                ),
                if (_isLoading) _buildLoadingIndicator(),
                _buildInputBar(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuotaBar() {
    if (isGuestUser(Supabase.instance.client.auth.currentUser)) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: const BoxDecoration(
          color: AppTheme.canvas,
          border: Border(bottom: BorderSide(color: AppTheme.ink, width: 2)),
        ),
        child: Text(
          'CREATE AN ACCOUNT TO UNLOCK THE AI STYLIST',
          style: GoogleFonts.spaceGrotesk(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: AppTheme.ink,
            letterSpacing: 0.5,
          ),
        ),
      );
    }
    // Guests never subscribe to the quota RPC: the early return above runs
    // first, so no `get_ai_quota` call is made for anonymous users.
    return _buildQuotaBarFrom(ref.watch(aiQuotaProvider));
  }

  Widget _buildQuotaBarFrom(AsyncValue<AIQuota> quotaAsync) {
    return quotaAsync.when(
      data: _buildQuotaContent,
      loading: () => const SizedBox(
        height: 40,
        child: Center(
          child: LinearProgressIndicator(
            minHeight: 3,
            color: AppTheme.primary,
            backgroundColor: Colors.white,
          ),
        ),
      ),
      error: (_, _) => Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: const BoxDecoration(
          color: AppTheme.secondary,
          border: Border(bottom: BorderSide(color: AppTheme.ink, width: 2)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.warning_amber,
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'QUOTA UNAVAILABLE (NETWORK ERROR)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            TextButton(
              onPressed: () => ref.invalidate(aiQuotaProvider),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                minimumSize: Size.zero,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'RETRY',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: 0.5,
                  decoration: TextDecoration.underline,
                  decorationColor: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuotaContent(AIQuota quota) {
    final exhausted = !quota.canAsk;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: exhausted ? AppTheme.secondary : AppTheme.canvas,
        border: const Border(bottom: BorderSide(color: AppTheme.ink, width: 2)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            exhausted
                ? 'Daily limit reached'
                : '${quota.remaining} of ${quota.dailyLimit} left today',
            style: GoogleFonts.spaceGrotesk(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: exhausted ? Colors.white : AppTheme.ink,
              letterSpacing: 0.5,
            ),
          ),
          if (quota.isPro)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.primary,
                border: Border.all(color: AppTheme.ink, width: 2),
              ),
              child: Text(
                'PRO',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: 1,
                ),
              ),
            )
          else if (exhausted)
            GestureDetector(
              onTap: () => context.push('/profile/pro'),
              child: Text(
                'UPGRADE',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: 0.5,
                  decoration: TextDecoration.underline,
                  decorationColor: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return EmptyStates.styleMeEmpty(onAddItem: () => context.go('/capture'));
  }

  Widget _buildMessageList(List<ClothingItem> items) {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: _messages.length,
      itemBuilder: (context, index) {
        final msg = _messages[index];
        return _buildMessageBubble(msg, items);
      },
    );
  }

  Widget _buildMessageBubble(_ChatMessage msg, List<ClothingItem> allItems) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildUserBubble(msg.userPrompt),
          const SizedBox(height: 8),
          _buildAiBubble(msg, allItems),
        ],
      ),
    );
  }

  Widget _buildUserBubble(String text) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.8,
        ),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.primary,
          border: Border.all(color: AppTheme.ink, width: 2),
        ),
        child: Text(
          text,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            color: Colors.white,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildAiBubble(_ChatMessage msg, List<ClothingItem> allItems) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.92,
          ),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: msg.isError
                ? AppTheme.secondary.withValues(alpha: 0.15)
                : Colors.white,
            border: Border.all(color: AppTheme.ink, width: 2),
            boxShadow: const [
              BoxShadow(color: AppTheme.ink, offset: Offset(3, 3)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'STYLIST',
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.secondary,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const Spacer(),
                  if (msg.suggestion.itemIndices.isNotEmpty)
                    Text(
                      '${msg.suggestion.itemIndices.length} items',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        color: AppTheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              MarkdownBody(
                data: msg.isError ? msg.suggestion.text : msg.suggestion.text,
                styleSheet: MarkdownStyleSheet(
                  h2: GoogleFonts.spaceGrotesk(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.ink,
                  ),
                  h3: GoogleFonts.spaceGrotesk(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.ink,
                  ),
                  p: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    color: AppTheme.ink,
                    fontWeight: FontWeight.w500,
                    height: 1.6,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (msg.suggestion.itemIndices.isNotEmpty) ...[
          const SizedBox(height: 8),
          _buildItemCards(msg.suggestion.itemIndices, allItems),
        ],
      ],
    );
  }

  Widget _buildItemCards(List<int> indices, List<ClothingItem> allItems) {
    final items = indices
        .map((i) => i >= 0 && i < allItems.length ? allItems[i] : null)
        .whereType<ClothingItem>()
        .toList();

    if (items.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 140,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (context, index) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final item = items[index];
          return _ItemCard(item: item);
        },
      ),
    );
  }

  Widget _buildLoadingIndicator() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: AppTheme.ink, width: 2),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Getting suggestion...',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: AppTheme.ink,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputBar() {
    final isGuest = isGuestUser(Supabase.instance.client.auth.currentUser);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
      decoration: BoxDecoration(
        color: AppTheme.canvas,
        border: Border(top: BorderSide(color: AppTheme.ink, width: 3)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                border: Border.all(color: AppTheme.ink, width: 2),
              ),
              child: TextField(
                controller: _textController,
                enabled: !_isLoading && !isGuest,
                onSubmitted: (_) => _sendMessage(),
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  color: AppTheme.ink,
                  fontWeight: FontWeight.w500,
                ),
                decoration: InputDecoration(
                  hintText: isGuest
                      ? 'Create an account to use the stylist'
                      : 'Describe your outfit need...',
                  hintStyle: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    color: AppTheme.ink.withValues(alpha: 0.4),
                    fontWeight: FontWeight.w500,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _isLoading || isGuest ? null : _sendMessage,
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: _isLoading || isGuest
                    ? AppTheme.ink.withValues(alpha: 0.4)
                    : AppTheme.primary,
                border: Border.all(color: AppTheme.ink, width: 2),
                boxShadow: _isLoading || isGuest
                    ? []
                    : const [
                        BoxShadow(color: AppTheme.ink, offset: Offset(3, 3)),
                      ],
              ),
              child: const Icon(
                Icons.arrow_forward,
                color: Colors.white,
                size: 24,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  final ClothingItem item;

  const _ItemCard({required this.item});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 110,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppTheme.ink, width: 2),
        boxShadow: const [BoxShadow(color: AppTheme.ink, offset: Offset(2, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: item.imagePath != null && item.imagePath!.isNotEmpty
                ? ClothingImage(
                    path: item.imagePath,
                    fit: BoxFit.cover,
                    placeholder: const Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.ink,
                        ),
                      ),
                    ),
                    errorWidget: const Center(
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: AppTheme.ink,
                        size: 28,
                      ),
                    ),
                  )
                : const Center(
                    child: Icon(
                      Icons.image_not_supported_outlined,
                      color: AppTheme.ink,
                      size: 28,
                    ),
                  ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppTheme.ink, width: 2)),
            ),
            child: Text(
              item.toPromptString(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: AppTheme.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
