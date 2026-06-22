import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../config/supabase_config.dart';
import '../core/services/auth_service.dart';
import '../core/theme/theme.dart';

const List<Map<String, String>> kSlots = [
  {'key': 'early_bird',        'label': 'Early Bird',       'time': '5:00 – 7:00 AM'},
  {'key': 'morning',           'label': 'Morning',          'time': '7:00 – 9:00 AM'},
  {'key': 'daytime',           'label': 'Daytime',          'time': '9:00 – 11:00 AM'},
  {'key': 'evening',           'label': 'Evening',          'time': '4:00 – 6:00 PM'},
  {'key': 'late_evening',      'label': 'Late Evening',     'time': '6:00 – 9:00 PM'},
  {'key': 'weekend_morning',   'label': 'Weekend Morning',  'time': 'Sat–Sun 9:00 AM – 12:00 PM'},
  {'key': 'weekend_evening',   'label': 'Weekend Evening',  'time': 'Sat–Sun 4:00 – 6:00 PM'},
  {'key': 'weekend_late',      'label': 'Weekend Late',     'time': 'Sat–Sun 6:00 – 9:00 PM'},
];

class SlotSelectionPage extends StatefulWidget {
  final String subscriptionId;
  final String? initialSlot1;
  final String? initialSlot2;

  /// If true, shows a "Skip for now" option (used post-payment during onboarding).
  final bool showSkip;
  final VoidCallback? onDone;

  const SlotSelectionPage({
    super.key,
    required this.subscriptionId,
    this.initialSlot1,
    this.initialSlot2,
    this.showSkip = false,
    this.onDone,
  });

  @override
  State<SlotSelectionPage> createState() => _SlotSelectionPageState();
}

class _SlotSelectionPageState extends State<SlotSelectionPage> {
  String? _slot1;
  String? _slot2;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _slot1 = widget.initialSlot1;
    _slot2 = widget.initialSlot2;
  }

  Future<void> _save() async {
    if (_slot1 == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select your 1st preference')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final token = AuthService().accessToken ?? SupabaseConfig.anonKey;
      final res = await http.patch(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/community_subscriptions'
            '?id=eq.${widget.subscriptionId}'),
        headers: {
          'Content-Type': 'application/json',
          'apikey': SupabaseConfig.anonKey,
          'Authorization': 'Bearer $token',
          'Prefer': 'return=minimal',
        },
        body: jsonEncode({
          'slot_preference': _slot1,
          'slot_preference_2': _slot2,
        }),
      );
      if (res.statusCode != 200 && res.statusCode != 204) {
        throw Exception('Failed to save (${res.statusCode})');
      }
      if (mounted) {
        if (widget.onDone != null) {
          widget.onDone!();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Slot preferences saved')),
          );
          Navigator.pop(context, {'slot1': _slot1, 'slot2': _slot2});
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _onTap(String key) {
    setState(() {
      if (_slot1 == key) {
        // Deselect 1st — shift 2nd up
        _slot1 = _slot2;
        _slot2 = null;
      } else if (_slot2 == key) {
        _slot2 = null;
      } else if (_slot1 == null) {
        _slot1 = key;
      } else if (_slot2 == null) {
        _slot2 = key;
      } else {
        // Both filled — replace 2nd
        _slot2 = key;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Preferred Wash Slots'),
        actions: [
          if (widget.showSkip)
            TextButton(
              onPressed: widget.onDone,
              child: const Text('Skip', style: TextStyle(color: Colors.grey)),
            ),
        ],
      ),
      body: Column(
        children: [
          // Info banner
          Container(
            margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.blue.shade100),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.info_outline, size: 16, color: Colors.blue),
                  SizedBox(width: 6),
                  Text('How slot preference works',
                      style: TextStyle(fontWeight: FontWeight.w700,
                          fontSize: 13, color: Color(0xFF1E40AF))),
                ]),
                SizedBox(height: 6),
                Text(
                  'Pick your 1st and 2nd preferred time slots. We\'ll closely try to match — '
                  'early subscribers get priority. Exact slot is subject to team availability.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF1E40AF)),
                ),
              ],
            ),
          ),

          // Selection status
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Row(children: [
              _badge('1st', _slot1),
              const SizedBox(width: 10),
              _badge('2nd', _slot2),
            ]),
          ),

          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              itemCount: kSlots.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final slot = kSlots[i];
                final key = slot['key']!;
                final is1st = _slot1 == key;
                final is2nd = _slot2 == key;
                final isSelected = is1st || is2nd;

                return GestureDetector(
                  onTap: () => _onTap(key),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: is1st
                          ? AppTheme.primary
                          : is2nd
                              ? AppTheme.accent.withAlpha(220)
                              : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: isSelected
                              ? Colors.transparent
                              : Colors.grey.shade200),
                    ),
                    child: Row(children: [
                      Icon(Icons.access_time,
                          color: isSelected ? Colors.white : AppTheme.accent,
                          size: 20),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(slot['label']!,
                                style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                    color: isSelected ? Colors.white : AppTheme.primary)),
                            Text(slot['time']!,
                                style: TextStyle(
                                    fontSize: 12,
                                    color: isSelected ? Colors.white70 : Colors.grey)),
                          ],
                        ),
                      ),
                      if (is1st)
                        _rankBadge('1st', Colors.amber),
                      if (is2nd)
                        _rankBadge('2nd', Colors.white.withAlpha(180)),
                    ]),
                  ),
                );
              },
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            child: SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(height: 20, width: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('Save Preferences',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _badge(String rank, String? slotKey) {
    final slot = slotKey != null
        ? kSlots.firstWhere((s) => s['key'] == slotKey, orElse: () => {})
        : null;
    final label = slot?['label'] ?? 'Not selected';
    final hasValue = slotKey != null;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: hasValue ? AppTheme.primary.withAlpha(15) : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: hasValue ? AppTheme.primary.withAlpha(60) : Colors.grey.shade200),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$rank preference',
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600,
                  color: hasValue ? AppTheme.primary : Colors.grey)),
          const SizedBox(height: 2),
          Text(label,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700,
                  color: hasValue ? AppTheme.primary : Colors.grey),
              overflow: TextOverflow.ellipsis),
        ]),
      ),
    );
  }

  Widget _rankBadge(String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(label,
        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800,
            color: Color(0xFF01102B))),
  );
}
