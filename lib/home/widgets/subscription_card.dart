import 'package:flutter/material.dart';
import '../../core/models/subscription.dart';
import '../../core/models/subscription_plan.dart';
import '../../core/theme/theme.dart';

class SubscriptionCard extends StatelessWidget {
  final Subscription subscription;
  final DateTime? nextWashDate;

  const SubscriptionCard({super.key, required this.subscription, this.nextWashDate});

  bool get _isBasic => subscription.planType == PlanType.basic;

  @override
  Widget build(BuildContext context) {
    final isExpired = subscription.isExpired;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isExpired
              ? [Colors.grey.shade400, Colors.grey.shade600]
              : const [Color(0xFF2A4371), Color(0xFF01102B)],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                subscription.planType.displayName,
                style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 18),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isExpired
                      ? Colors.red.shade400
                      : Colors.green.shade400,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isExpired ? 'EXPIRED' : 'ACTIVE',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _stat('Washes Left', '${subscription.washesRemaining}'),
              const SizedBox(width: 24),
              _stat(
                'Next Wash',
                nextWashDate != null
                    ? '${nextWashDate!.day}/${nextWashDate!.month}'
                    : isExpired
                        ? 'Expired'
                        : 'TBD',
              ),
              const SizedBox(width: 24),
              // Basic plan: show "Alternate" instead of preferred days
              if (_isBasic)
                _stat('Schedule', 'Alt. days')
              else
                _stat(
                  'Days',
                  subscription.preferredDays.isNotEmpty
                      ? subscription.preferredDays
                          .map((d) => d[0].toUpperCase() + d.substring(1, 3))
                          .join('/')
                      : 'Not set',
                ),
            ],
          ),

          // Basic plan: show alternate-day info, no slot/day buttons
          if (_isBasic) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(20),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(children: [
                Icon(Icons.autorenew, color: Colors.white70, size: 14),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Alternate day wash — your coordinator assigns the session time.',
                    style: TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ),
              ]),
            ),
          ] else ...[
            // Pro plan: slot & day change buttons
            // (commented out — kept for when Pro plan goes live)
            // const SizedBox(height: 16),
            // Row(children: [
            //   Expanded(
            //     child: ElevatedButton.icon(
            //       onPressed: () => Navigator.pushNamed(
            //         context, '/subscription/slots', arguments: subscription),
            //       icon: const Icon(Icons.schedule, size: 16, color: AppTheme.accent),
            //       label: Text(
            //         subscription.slotPreference != null ? 'Change Slot' : 'Set Slot',
            //         style: const TextStyle(color: AppTheme.accent,
            //             fontWeight: FontWeight.w800, fontSize: 12),
            //       ),
            //       style: ElevatedButton.styleFrom(
            //         backgroundColor: Colors.white,
            //         foregroundColor: AppTheme.accent,
            //         elevation: 0,
            //         padding: const EdgeInsets.symmetric(vertical: 10),
            //         shape: RoundedRectangleBorder(
            //             borderRadius: BorderRadius.circular(12)),
            //       ),
            //     ),
            //   ),
            //   const SizedBox(width: 8),
            //   Expanded(
            //     child: ElevatedButton.icon(
            //       onPressed: () => Navigator.pushNamed(
            //         context, '/subscription/days', arguments: subscription),
            //       icon: const Icon(Icons.calendar_month, size: 16, color: AppTheme.accent),
            //       label: Text(
            //         subscription.preferredDays.isNotEmpty ? 'Change Days' : 'Set Days',
            //         style: const TextStyle(color: AppTheme.accent,
            //             fontWeight: FontWeight.w800, fontSize: 12),
            //       ),
            //       style: ElevatedButton.styleFrom(
            //         backgroundColor: Colors.white,
            //         foregroundColor: AppTheme.accent,
            //         elevation: 0,
            //         padding: const EdgeInsets.symmetric(vertical: 10),
            //         shape: RoundedRectangleBorder(
            //             borderRadius: BorderRadius.circular(12)),
            //       ),
            //     ),
            //   ),
            // ]),
          ],

          if (isExpired) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () =>
                    Navigator.pushNamed(context, '/subscription/plans'),
                style:
                    ElevatedButton.styleFrom(backgroundColor: Colors.white),
                child: const Text('Renew Now',
                    style: TextStyle(
                        color: AppTheme.accent,
                        fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _stat(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(color: Colors.white54, fontSize: 11)),
          Text(value,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 15)),
        ],
      );
}
