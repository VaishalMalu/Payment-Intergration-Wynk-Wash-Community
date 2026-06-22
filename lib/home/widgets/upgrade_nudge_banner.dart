import 'package:flutter/material.dart';
import '../../core/models/subscription.dart';

/// Persistent upgrade nudge for Ultra users — shown throughout the app.
/// Designed to be hard to ignore (YouTube Premium style).
class UpgradeNudgeBanner extends StatefulWidget {
  final Subscription? subscription;
  /// compact = smaller inline version for use inside cards/calendar
  final bool compact;

  const UpgradeNudgeBanner({super.key, this.subscription, this.compact = false});

  @override
  State<UpgradeNudgeBanner> createState() => _UpgradeNudgeBannerState();
}

class _UpgradeNudgeBannerState extends State<UpgradeNudgeBanner>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulse;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
    _scale = Tween<double>(begin: 1.0, end: 1.03).animate(
      CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _upgrade(BuildContext context) {
    Navigator.pushNamed(context, '/subscription/upgrade',
        arguments: widget.subscription);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.compact) return _buildCompact(context);
    return _buildFull(context);
  }

  Widget _buildFull(BuildContext context) {
    return ScaleTransition(
      scale: _scale,
      child: GestureDetector(
        onTap: () => _upgrade(context),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF1A237E), Color(0xFF01102B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF2A4371).withAlpha(80),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.amber.withAlpha(40),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.star, color: Colors.amber, size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Upgrade to Ultra Pro',
                          style: TextStyle(color: Colors.white,
                              fontWeight: FontWeight.w900, fontSize: 15)),
                      Text('Washes every 2 days + choose your time slot',
                          style: TextStyle(color: Colors.white60, fontSize: 12)),
                    ]),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.amber,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text('Upgrade',
                        style: TextStyle(fontWeight: FontWeight.w900,
                            fontSize: 12, color: Color(0xFF01102B))),
                  ),
                ]),
              ),
              // Feature pills
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Row(children: [
                  _pill('⚡ Alternate days'),
                  const SizedBox(width: 8),
                  _pill('🕐 Slot selection'),
                  const SizedBox(width: 8),
                  _pill('🏆 Priority'),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompact(BuildContext context) {
    return GestureDetector(
      onTap: () => _upgrade(context),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
              colors: [Color(0xFF2A4371), Color(0xFF01102B)]),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(children: [
          const Icon(Icons.star, color: Colors.amber, size: 16),
          const SizedBox(width: 8),
          const Expanded(
            child: Text('Upgrade to Ultra Pro — flexible slots & faster cleaning',
                style: TextStyle(color: Colors.white, fontSize: 12,
                    fontWeight: FontWeight.w600)),
          ),
          const Icon(Icons.chevron_right, color: Colors.white54, size: 18),
        ]),
      ),
    );
  }

  Widget _pill(String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: Colors.white.withAlpha(20),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(label,
        style: const TextStyle(color: Colors.white70, fontSize: 10,
            fontWeight: FontWeight.w600)),
  );
}
