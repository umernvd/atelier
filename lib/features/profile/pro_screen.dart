import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers/ai_providers.dart';
import '../../core/services/ai_service.dart';
import '../../core/services/guest_closet_service.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/brutalist_button.dart';

class ProScreen extends ConsumerStatefulWidget {
  const ProScreen({super.key});

  @override
  ConsumerState<ProScreen> createState() => _ProScreenState();
}

class _ProScreenState extends ConsumerState<ProScreen>
    with WidgetsBindingObserver {
  final _codeController = TextEditingController();
  bool _isRedeeming = false;
  bool _isStartingCheckout = false;
  bool _isOpeningPortal = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _codeController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The Stripe webhook is the source of truth; refresh when the user comes
    // back from the browser.
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(aiQuotaProvider);
    }
  }

  Future<void> _startCheckout({String plan = 'pro_monthly'}) async {
    if (_isStartingCheckout) return;

    setState(() => _isStartingCheckout = true);
    try {
      final url = await ref.read(aiServiceProvider).createCheckoutUrl(
            plan: plan,
          );
      final launched = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        throw const AIServiceException(
          'Could not open the payment page. Please try again.',
        );
      }
    } on AIServiceException catch (e) {
      if (mounted) _showError(e.message);
    } catch (_) {
      if (mounted) {
        _showError('Could not open the payment page. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() => _isStartingCheckout = false);
      }
    }
  }

  Future<void> _openPortal() async {
    if (_isOpeningPortal) return;

    setState(() => _isOpeningPortal = true);
    try {
      final url = await ref.read(aiServiceProvider).createPortalUrl();
      final launched = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        throw const AIServiceException(
          'Could not open subscription management. Please try again.',
        );
      }
    } on AIServiceException catch (e) {
      if (mounted) _showError(e.message);
    } catch (_) {
      if (mounted) {
        _showError(
          'Could not open subscription management. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isOpeningPortal = false);
      }
    }
  }

  Future<void> _redeem() async {
    final code = _codeController.text.trim();
    if (code.isEmpty || _isRedeeming) return;

    setState(() => _isRedeeming = true);
    try {
      final result =
          await ref.read(aiServiceProvider).redeemProCode(code);
      if (!mounted) return;
      ref.invalidate(aiQuotaProvider);
      setState(() => _isRedeeming = false);
      _codeController.clear();
      final expiry = result.expiresAt;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: AppTheme.canvas,
          shape: const RoundedRectangleBorder(
            side: BorderSide(color: AppTheme.ink, width: 3),
          ),
          title: Text(
            'PRO ACTIVATED',
            style: GoogleFonts.spaceGrotesk(
              fontWeight: FontWeight.w900,
              color: AppTheme.ink,
            ),
          ),
          content: Text(
            expiry == null
                ? 'Your Pro plan is active.'
                : 'Your Pro plan is active until '
                    '${_formatDate(expiry)}.',
            style: GoogleFonts.plusJakartaSans(color: AppTheme.ink),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'NICE',
                style: GoogleFonts.spaceGrotesk(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primary,
                ),
              ),
            ),
          ],
        ),
      );
    } on AIServiceException catch (e) {
      if (!mounted) return;
      setState(() => _isRedeeming = false);
      _showError(e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isRedeeming = false);
      _showError('Could not redeem that code. Please try again.');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showDemoToast(String gateway) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$gateway requires a merchant account (business registration). '
          'Demo uses Stripe test mode.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  static String _formatDate(DateTime date) {
    final local = date.toLocal();
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${local.day} ${months[local.month - 1]} ${local.year}';
  }

  @override
  Widget build(BuildContext context) {
    if (isGuestUser(Supabase.instance.client.auth.currentUser)) {
      return Scaffold(
        backgroundColor: AppTheme.canvas,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: () => context.pop(),
                  child: const Icon(Icons.arrow_back, color: AppTheme.ink),
                ),
                const Spacer(),
                Text(
                  'CREATE AN ACCOUNT',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.ink,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Guest closets stay on this device. Create an account to use AI features, redeem codes, or manage a subscription.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    height: 1.5,
                    color: AppTheme.ink,
                  ),
                ),
                const Spacer(flex: 2),
              ],
            ),
          ),
        ),
      );
    }

    final quotaAsync = ref.watch(aiQuotaProvider);
    final quota = quotaAsync.valueOrNull ?? AIQuota.fallback;

    return Scaffold(
      backgroundColor: AppTheme.canvas,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 48),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: () => context.pop(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.arrow_back, color: AppTheme.ink),
                    const SizedBox(width: 8),
                    Text(
                      'BACK',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.ink,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'ATELIER PRO',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.ink,
                  letterSpacing: -1.0,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                quota.isPro
                    ? 'You are on Pro. ${quota.remaining} of '
                        '${quota.dailyLimit} suggestions left today.'
                    : 'Free plan: ${quota.remaining} of '
                        '${quota.dailyLimit} suggestions left today.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  color: AppTheme.ink,
                ),
              ),
              const SizedBox(height: 24),
              _PlanCard(
                title: 'FREE',
                price: 'PKR 0',
                highlight: !quota.isPro,
                features: const [
                  '5 AI stylist suggestions per day',
                  'Unlimited closet items',
                  'On-device background removal',
                ],
              ),
              const SizedBox(height: 16),
              _PlanCard(
                title: 'PRO',
                price: 'More per day',
                highlight: quota.isPro,
                features: const [
                  '50 AI stylist suggestions per day',
                  'Priority place in the AI queue',
                  'Early access to new features',
                  'Cancel anytime',
                ],
              ),
              const SizedBox(height: 28),
              if (!quota.isPro) ...[
                BrutalistButton(
                  text: _isStartingCheckout
                      ? 'OPENING CHECKOUT...'
                      : 'UPGRADE MONTHLY',
                  backgroundColor: _isStartingCheckout
                      ? AppTheme.secondary.withValues(alpha: 0.6)
                      : AppTheme.secondary,
                  textColor: Colors.white,
                  icon: Icons.credit_card,
                  onPressed: _isStartingCheckout
                      ? () {}
                      : () => _startCheckout(),
                ),
                const SizedBox(height: 12),
                BrutalistButton(
                  text: _isStartingCheckout ? 'PLEASE WAIT' : 'UPGRADE YEARLY',
                  backgroundColor: Colors.white,
                  textColor: AppTheme.ink,
                  onPressed: _isStartingCheckout
                      ? () {}
                      : () => _startCheckout(plan: 'pro_yearly'),
                ),
                const SizedBox(height: 10),
                Text(
                  'Secure card checkout is handled by Stripe in your browser. '
                  'Cancel anytime.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: AppTheme.ink.withValues(alpha: 0.6),
                  ),
                ),
              ] else ...[
                BrutalistButton(
                  text: _isOpeningPortal
                      ? 'OPENING...'
                      : 'MANAGE SUBSCRIPTION',
                  backgroundColor: AppTheme.canvas,
                  textColor: AppTheme.ink,
                  icon: Icons.settings,
                  onPressed: _isOpeningPortal ? () {} : _openPortal,
                ),
                const SizedBox(height: 10),
                Text(
                  'Opens the Stripe billing portal to update your card or '
                  'cancel. Pro codes are not managed there.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: AppTheme.ink.withValues(alpha: 0.6),
                  ),
                ),
              ],
              const SizedBox(height: 28),

              // Pakistani payment gateways (mocked for FYP demo)
              Text(
                'LOCAL PAYMENTS (DEMO ONLY)',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.ink.withValues(alpha: 0.6),
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 10),
              BrutalistButton(
                text: 'JAZZCASH — PKR 2,000/MO',
                backgroundColor: Colors.green.shade700,
                textColor: Colors.white,
                icon: Icons.account_balance_wallet,
                onPressed: () => _showDemoToast('JazzCash'),
              ),
              const SizedBox(height: 10),
              BrutalistButton(
                text: 'EASYPAISA — PKR 20,000/YR',
                backgroundColor: Colors.blue.shade700,
                textColor: Colors.white,
                icon: Icons.account_balance_wallet,
                onPressed: () => _showDemoToast('Easypaisa'),
              ),
              const SizedBox(height: 10),
              Text(
                'Requires merchant account (business registration). '
                'Demo uses Stripe test mode.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11,
                  color: AppTheme.ink.withValues(alpha: 0.5),
                ),
              ),
              const SizedBox(height: 28),

              Text(
                'REDEEM UPGRADE CODE',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.ink.withValues(alpha: 0.6),
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: Theme.of(context).dividerColor,
                    width: 3,
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: TextField(
                  controller: _codeController,
                  textCapitalization: TextCapitalization.characters,
                  enabled: !_isRedeeming,
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                    color: Theme.of(context).textTheme.bodyLarge?.color,
                  ),
                  decoration: InputDecoration(
                    hintText: 'ATELIER-XXXX-XXXX',
                    hintStyle: GoogleFonts.spaceGrotesk(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                      color: Theme.of(context).textTheme.bodyMedium?.color?.withValues(alpha: 0.4),
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  onSubmitted: (_) => _redeem(),
                ),
              ),
              const SizedBox(height: 12),
              BrutalistButton(
                text: _isRedeeming ? 'REDEEMING...' : 'REDEEM CODE',
                backgroundColor:
                    _isRedeeming ? AppTheme.primary.withValues(alpha: 0.6) : AppTheme.primary,
                textColor: Colors.white,
                icon: Icons.workspace_premium,
                onPressed: _isRedeeming ? () {} : _redeem,
              ),
              const SizedBox(height: 20),
              Text(
                'Card payments are handled by Stripe in your browser. Pro '
                'codes remain an alternative upgrade path — both grant the '
                'same daily limits.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  height: 1.5,
                  color: AppTheme.ink.withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  final String title;
  final String price;
  final bool highlight;
  final List<String> features;

  const _PlanCard({
    required this.title,
    required this.price,
    required this.highlight,
    required this.features,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: highlight ? AppTheme.primary : Colors.white,
        border: Border.all(color: AppTheme.ink, width: 3),
        boxShadow: const [
          BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: highlight ? Colors.white : AppTheme.ink,
                  letterSpacing: -0.5,
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: highlight ? Colors.white : AppTheme.canvas,
                  border: Border.all(color: AppTheme.ink, width: 2),
                ),
                child: Text(
                  highlight ? 'CURRENT' : price,
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.ink,
                    letterSpacing: 1,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final feature in features)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.check,
                    size: 18,
                    color: highlight ? Colors.white : AppTheme.ink,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      feature,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        color: highlight ? Colors.white : AppTheme.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
