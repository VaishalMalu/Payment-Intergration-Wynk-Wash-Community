import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config/supabase_config.dart';
import '../core/services/auth_service.dart';
import '../core/theme/theme.dart';

const _days = [
  {'key': 'monday',    'label': 'Monday',    'short': 'Mon'},
  {'key': 'tuesday',   'label': 'Tuesday',   'short': 'Tue'},
  {'key': 'wednesday', 'label': 'Wednesday', 'short': 'Wed'},
  {'key': 'thursday',  'label': 'Thursday',  'short': 'Thu'},
  {'key': 'friday',    'label': 'Friday',    'short': 'Fri'},
  {'key': 'saturday',  'label': 'Saturday',  'short': 'Sat'},
  {'key': 'sunday',    'label': 'Sunday',    'short': 'Sun'},
];

const _requiredDays = 3;

class DaySelectionPage extends StatefulWidget {
  final String subscriptionId;
  final List<String> initialDays;
  final bool showSkip;
  final VoidCallback? onDone;

  const DaySelectionPage({
    super.key,
    required this.subscriptionId,
    this.initialDays = const [],
    this.showSkip = false,
    this.onDone,
  });

  @override
  State<DaySelectionPage> createState() => _DaySelectionPageState();
}

class _DaySelectionPageState extends State<DaySelectionPage> {
  late Set<String> _selected;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selected = Set.from(widget.initialDays);
  }

  void _toggle(String key) {
    setState(() {
      if (_selected.contains(key)) {
        _selected.remove(key);
      } else if (_selected.length < _requiredDays) {
        _selected.add(key);
      }
    });
  }

  Future<void> _save() async {
    if (_selected.length != _requiredDays) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select exactly 3 days')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final token = AuthService().accessToken ?? SupabaseConfig.anonKey;
      // Convert Set to ordered list (Mon→Sun order)
      final ordered = _days
          .map((d) => d['key']!)
          .where((k) => _selected.contains(k))
          .toList();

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
        body: jsonEncode({'preferred_days': ordered}),
      );
      if (res.statusCode != 200 && res.statusCode != 204) {
        throw Exception('Failed to save (${res.statusCode})');
      }
      if (mounted) {
        if (widget.onDone != null) {
          widget.onDone!();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Preferred days saved')),
          );
          Navigator.pop(context);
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

  @override
  Widget build(BuildContext context) {
    final remaining = _requiredDays - _selected.length;
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Preferred Wash Days'),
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
                  Text('How wash days work',
                      style: TextStyle(fontWeight: FontWeight.w700,
                          fontSize: 13, color: Color(0xFF1E40AF))),
                ]),
                SizedBox(height: 6),
                Text(
                  'Pick 3 days you\'d prefer your car to be washed each week. '
                  'We\'ll do our best to match — early subscribers get priority. '
                  'Actual schedule is subject to team availability.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF1E40AF)),
                ),
              ],
            ),
          ),

          // Selection counter
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(children: [
              Text(
                _selected.length == _requiredDays
                    ? '✓ 3 days selected'
                    : 'Select $remaining more ${remaining == 1 ? 'day' : 'days'}',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: _selected.length == _requiredDays
                      ? Colors.green.shade700
                      : AppTheme.primary,
                ),
              ),
              const Spacer(),
              // Mini preview chips
              ..._days
                  .where((d) => _selected.contains(d['key']))
                  .map((d) => Container(
                        margin: const EdgeInsets.only(left: 4),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppTheme.primary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(d['short']!,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700)),
                      )),
            ]),
          ),

          // Day grid
          Expanded(
            child: GridView.count(
              crossAxisCount: 2,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.4,
              children: _days.map((day) {
                final key = day['key']!;
                final isSelected = _selected.contains(key);
                final isDisabled =
                    !isSelected && _selected.length >= _requiredDays;
                final isWeekend =
                    key == 'saturday' || key == 'sunday';

                return GestureDetector(
                  onTap: isDisabled ? null : () => _toggle(key),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppTheme.primary
                          : isDisabled
                              ? Colors.grey.shade100
                              : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected
                            ? AppTheme.primary
                            : isDisabled
                                ? Colors.grey.shade200
                                : Colors.grey.shade300,
                        width: isSelected ? 2 : 1,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                  color: AppTheme.primary.withAlpha(40),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3))
                            ]
                          : [],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (isSelected)
                          const Icon(Icons.check_circle,
                              color: Colors.white, size: 18)
                        else
                          Icon(
                            isWeekend
                                ? Icons.weekend_outlined
                                : Icons.calendar_today_outlined,
                            size: 16,
                            color: isDisabled
                                ? Colors.grey.shade400
                                : AppTheme.accent,
                          ),
                        const SizedBox(width: 8),
                        Text(
                          day['label']!,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: isSelected
                                ? Colors.white
                                : isDisabled
                                    ? Colors.grey.shade400
                                    : AppTheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            child: SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: (_saving || _selected.length != _requiredDays)
                    ? null
                    : _save,
                child: _saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : const Text('Save Preferences',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
