import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config/supabase_config.dart';
import '../core/services/auth_service.dart';
import '../core/theme/theme.dart';

class NotificationPreferencesPage extends StatefulWidget {
  const NotificationPreferencesPage({super.key});

  @override
  State<NotificationPreferencesPage> createState() =>
      _NotificationPreferencesPageState();
}

class _NotificationPreferencesPageState
    extends State<NotificationPreferencesPage> {
  bool _washComplete = true;
  bool _skipConfirm = true;
  bool _expiry = true;
  bool _loading = true;
  bool _saving = false;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'apikey': SupabaseConfig.anonKey,
    'Authorization':
        'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final userId = AuthService().userId;
    if (userId == null) return;
    final res = await http.get(
      Uri.parse(
        '${SupabaseConfig.url}/rest/v1/users?id=eq.$userId&select=notif_wash_complete,notif_skip_confirm,notif_expiry',
      ),
      headers: _headers,
    );
    if (res.statusCode == 200) {
      final list = jsonDecode(res.body) as List;
      if (list.isNotEmpty) {
        final u = list.first as Map<String, dynamic>;
        setState(() {
          _washComplete = u['notif_wash_complete'] as bool? ?? true;
          _skipConfirm = u['notif_skip_confirm'] as bool? ?? true;
          _expiry = u['notif_expiry'] as bool? ?? true;
        });
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final userId = AuthService().userId;
    if (userId == null) return;
    setState(() => _saving = true);
    await http.patch(
      Uri.parse('${SupabaseConfig.url}/rest/v1/users?id=eq.$userId'),
      headers: _headers,
      body: jsonEncode({
        'notif_wash_complete': _washComplete,
        'notif_skip_confirm': _skipConfirm,
        'notif_expiry': _expiry,
      }),
    );
    if (mounted) {
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Preferences saved')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Notification Preferences'),
        actions: [
          if (_saving)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(
                child: SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body:
          _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _PrefTile(
                    title: 'Wash Completed',
                    subtitle: 'Get notified when your car wash is done',
                    value: _washComplete,
                    onChanged: (v) => setState(() => _washComplete = v),
                  ),
                  _PrefTile(
                    title: 'Skip Confirmation',
                    subtitle: 'Confirm when you skip a wash day',
                    value: _skipConfirm,
                    onChanged: (v) => setState(() => _skipConfirm = v),
                  ),
                  _PrefTile(
                    title: 'Subscription Expiry',
                    subtitle: 'Reminder 7 days before your plan expires',
                    value: _expiry,
                    onChanged: (v) => setState(() => _expiry = v),
                  ),
                ],
              ),
    );
  }
}

class _PrefTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _PrefTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: SwitchListTile(
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: AppTheme.primary,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
        value: value,
        onChanged: onChanged,
        activeTrackColor: AppTheme.accent,
      ),
    );
  }
}
