import 'package:flutter/material.dart';
import '../../core/models/subscription.dart';
import '../../core/models/wash_day.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/subscription_service.dart';
import '../../core/theme/theme.dart';

class SkipToggle extends StatefulWidget {
  final Subscription subscription;
  final WashDay? nextWashDay;
  final VoidCallback onSkipped;

  const SkipToggle({
    super.key,
    required this.subscription,
    required this.nextWashDay,
    required this.onSkipped,
  });

  @override
  State<SkipToggle> createState() => _SkipToggleState();
}

class _SkipToggleState extends State<SkipToggle> {
  int _skipsUsed = 0;
  bool _loading = true;
  bool _skipping = false;

  @override
  void initState() {
    super.initState();
    _loadSkips();
  }

  Future<void> _loadSkips() async {
    final count = await SubscriptionService().getSkipsUsedThisMonth(
      widget.subscription.id,
    );
    if (mounted)
      setState(() {
        _skipsUsed = count;
        _loading = false;
      });
  }

  Future<void> _skip() async {
    if (widget.nextWashDay == null) return;
    setState(() => _skipping = true);
    try {
      final result = await SubscriptionService().skipWash(
        subscriptionId: widget.subscription.id,
        userId: AuthService().userId!,
        washDate: widget.nextWashDay!.washDate,
      );
      if (mounted) {
        setState(() => _skipsUsed = result['skips_used'] as int);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Wash skipped. ${result['skips_remaining']} skips remaining this month.',
            ),
          ),
        );
        widget.onSkipped();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _skipping = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.nextWashDay == null) return const SizedBox.shrink();

    final isSkipped = widget.nextWashDay!.isSkipped;
    final limitReached = _skipsUsed >= 3;
    final canSkip = !isSkipped && !limitReached && widget.subscription.isActive;
    final d = widget.nextWashDay!.washDate;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Next Wash: ${d.day}/${d.month}/${d.year}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primary,
                  ),
                ),
                const SizedBox(height: 4),
                if (_loading)
                  const Text(
                    'Loading...',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  )
                else
                  Text(
                    limitReached
                        ? 'Skip limit reached (3/3 this month)'
                        : isSkipped
                        ? 'Already skipped'
                        : '${3 - _skipsUsed} skips remaining this month',
                    style: TextStyle(
                      color: limitReached ? Colors.red : Colors.grey,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          if (_skipping)
            const SizedBox(
              height: 24,
              width: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Switch(
              value: isSkipped,
              onChanged: canSkip ? (_) => _skip() : null,
              activeTrackColor: Colors.orange,
            ),
        ],
      ),
    );
  }
}
