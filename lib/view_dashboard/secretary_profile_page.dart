import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config/supabase_config.dart';
import '../core/theme/theme.dart';
import 'apartment_location_setup.dart';

class SecretaryProfilePage extends StatefulWidget {
  final Map<String, dynamic> loginData;

  const SecretaryProfilePage({super.key, required this.loginData});

  @override
  State<SecretaryProfilePage> createState() => _SecretaryProfilePageState();
}

class _SecretaryProfilePageState extends State<SecretaryProfilePage> {
  Map<String, dynamic>? _apartment;
  bool _loading = true;

  // local mutable copies of editable fields
  late String _aptName;
  late String _secName;
  late String _city;
  late String _address;
  late String _contactName;
  late String _contactPhone;

  @override
  void initState() {
    super.initState();
    _aptName = widget.loginData['apartment_name'] as String? ?? '';
    _secName = widget.loginData['sec_name'] as String? ??
        widget.loginData['name'] as String? ?? '';
    _city = widget.loginData['city'] as String? ?? '';
    _address = widget.loginData['full_address'] as String? ??
        widget.loginData['address'] as String? ?? '';
    _contactName = widget.loginData['contact_name'] as String? ?? '';
    _contactPhone = widget.loginData['contact_phone'] as String? ?? '';
    _loadApartment();
  }

  Future<void> _loadApartment() async {
    final aptId = widget.loginData['apartment_id'] as String?;
    if (aptId == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final res = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/apartments?id=eq.$aptId&select=*'),
        headers: {
          'apikey': SupabaseConfig.anonKey,
          'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
        },
      );
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List;
        if (list.isNotEmpty && mounted) {
          final apt = list.first as Map<String, dynamic>;
          setState(() {
            _apartment = apt;
            _aptName = apt['name'] as String? ?? _aptName;
            _city = apt['city'] as String? ?? _city;
            _address = apt['full_address'] as String? ?? _address;
          });
        }
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openEditSheet() {
    final aptCtrl = TextEditingController(text: _aptName);
    final secCtrl = TextEditingController(text: _secName);
    final cityCtrl = TextEditingController(text: _city);
    final addrCtrl = TextEditingController(text: _address);
    final contactNameCtrl = TextEditingController(text: _contactName);
    final contactPhoneCtrl = TextEditingController(text: _contactPhone);
    bool saving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                        color: Colors.grey[300],
                        borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const Text('Edit Profile',
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.primary)),
                const SizedBox(height: 20),
                _EditField(
                    controller: secCtrl,
                    label: 'Secretary Name',
                    icon: Icons.person_outline),
                const SizedBox(height: 14),
                _EditField(
                    controller: aptCtrl,
                    label: 'Apartment Name',
                    icon: Icons.apartment),
                const SizedBox(height: 14),
                _EditField(
                    controller: addrCtrl,
                    label: 'Address',
                    icon: Icons.location_city),
                const SizedBox(height: 14),
                _EditField(
                    controller: cityCtrl,
                    label: 'City',
                    icon: Icons.location_on_outlined),
                const SizedBox(height: 14),
                _EditField(
                    controller: contactNameCtrl,
                    label: 'Contact Name',
                    icon: Icons.badge_outlined),
                const SizedBox(height: 14),
                _EditField(
                    controller: contactPhoneCtrl,
                    label: 'Contact Phone',
                    icon: Icons.phone_outlined,
                    keyboardType: TextInputType.phone),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: saving
                        ? null
                        : () async {
                            setSheet(() => saving = true);
                            await _saveEdits(
                              newSecName: secCtrl.text.trim(),
                              newAptName: aptCtrl.text.trim(),
                              newAddress: addrCtrl.text.trim(),
                              newCity: cityCtrl.text.trim(),
                              newContactName: contactNameCtrl.text.trim(),
                              newContactPhone: contactPhoneCtrl.text.trim(),
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    child: saving
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2))
                        : const Text('Save Changes',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _saveEdits({
    required String newSecName,
    required String newAptName,
    required String newAddress,
    required String newCity,
    required String newContactName,
    required String newContactPhone,
  }) async {
    final aptId = widget.loginData['apartment_id'] as String?;
    final loginId = widget.loginData['login_id'] as String? ??
        widget.loginData['id'] as String?;
    final secId = widget.loginData['id'] as String? ??
        widget.loginData['secretary_id'] as String?;

    try {
      // Update apartment name, address, city
      if (aptId != null) {
        await http.patch(
          Uri.parse(
              '${SupabaseConfig.url}/rest/v1/apartments?id=eq.$aptId'),
          headers: {
            'Content-Type': 'application/json',
            'apikey': SupabaseConfig.anonKey,
            'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
            'Prefer': 'return=minimal',
          },
          body: jsonEncode({
            'name': newAptName,
            'full_address': newAddress,
            'city': newCity,
          }),
        );
      }

      // Update contact_name and contact_phone in apartment_view_logins
      if (loginId != null) {
        await http.patch(
          Uri.parse(
              '${SupabaseConfig.url}/rest/v1/apartment_view_logins?id=eq.$loginId'),
          headers: {
            'Content-Type': 'application/json',
            'apikey': SupabaseConfig.anonKey,
            'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
            'Prefer': 'return=minimal',
          },
          body: jsonEncode({
            if (newContactName.isNotEmpty) 'contact_name': newContactName,
            if (newContactPhone.isNotEmpty) 'contact_phone': newContactPhone,
          }),
        );
      }

      // Update secretary name in community_secretaries or profiles table
      if (secId != null) {
        final r = await http.patch(
          Uri.parse(
              '${SupabaseConfig.url}/rest/v1/community_secretaries?id=eq.$secId'),
          headers: {
            'Content-Type': 'application/json',
            'apikey': SupabaseConfig.anonKey,
            'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
            'Prefer': 'return=minimal',
          },
          body: jsonEncode({'name': newSecName}),
        );
        if (r.statusCode == 404 || r.statusCode == 406) {
          await http.patch(
            Uri.parse(
                '${SupabaseConfig.url}/rest/v1/profiles?id=eq.$secId'),
            headers: {
              'Content-Type': 'application/json',
              'apikey': SupabaseConfig.anonKey,
              'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
              'Prefer': 'return=minimal',
            },
            body: jsonEncode({'name': newSecName}),
          );
        }
      }

      if (mounted) {
        setState(() {
          _secName = newSecName;
          _aptName = newAptName;
          _address = newAddress;
          _city = newCity;
          _contactName = newContactName;
          _contactPhone = newContactPhone;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile updated successfully')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error saving: $e'),
              backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final handle = widget.loginData['login_handle'] as String? ?? '-';

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Edit Profile',
            onPressed: _openEditSheet,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  // Avatar + name
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                          colors: [Color(0xFF2A4371), Color(0xFF01102B)]),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 36,
                          backgroundColor: Colors.white.withAlpha(40),
                          child: const Icon(Icons.apartment,
                              color: Colors.white, size: 36),
                        ),
                        const SizedBox(height: 12),
                        Text(_aptName,
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 20)),
                        const SizedBox(height: 4),
                        Text(handle,
                            style: const TextStyle(
                                color: Colors.white60, fontSize: 13)),
                        if (_city.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.location_on,
                                  color: Colors.white54, size: 14),
                              const SizedBox(width: 4),
                              Text(_city,
                                  style: const TextStyle(
                                      color: Colors.white54, fontSize: 12)),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Contact details
                  _SectionCard(
                    title: 'Contact Details',
                    children: [
                      if (_contactName.isNotEmpty)
                        _InfoRow(Icons.badge_outlined, 'Contact Name', _contactName),
                      if (_contactPhone.isNotEmpty)
                        _InfoRow(Icons.phone_outlined, 'Phone', _contactPhone),
                      if (_contactName.isEmpty && _contactPhone.isEmpty)
                        const _InfoRow(Icons.info_outline, 'Contact',
                            'Not set — tap edit to add',
                            valueColor: Colors.orange),
                    ],
                  ),                  const SizedBox(height: 16),

                  // Apartment details
                  _SectionCard(
                    title: 'Apartment Details',
                    children: [
                      _InfoRow(Icons.apartment, 'Name', _aptName),
                      if (_address.isNotEmpty)
                        _InfoRow(Icons.location_city, 'Address', _address),
                      if (_city.isNotEmpty)
                        _InfoRow(Icons.location_on, 'City', _city),
                      if (_apartment?['total_flats'] != null &&
                          (_apartment!['total_flats'] as int) > 0)
                        _InfoRow(Icons.door_front_door_outlined, 'Total Flats',
                            '${_apartment!['total_flats']}'),
                      _InfoRow(Icons.key_outlined, 'Login Handle', handle),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Location section
                  _SectionCard(
                    title: 'Apartment Location',
                    children: [
                      if (_apartment?['location_set'] == true) ...[
                        const _InfoRow(Icons.check_circle, 'Status',
                            'Location set',
                            valueColor: Colors.green),
                        if (_apartment?['full_address'] != null)
                          _InfoRow(Icons.map, 'Address',
                              (_apartment!['full_address'] ?? '').toString()),
                        if (_apartment?['latitude'] != null &&
                            _apartment?['longitude'] != null)
                          _InfoRow(
                            Icons.gps_fixed,
                            'Coordinates',
                            '${(_apartment!['latitude'] as num).toStringAsFixed(5)}, '
                                '${(_apartment!['longitude'] as num).toStringAsFixed(5)}',
                          ),
                      ] else
                        const _InfoRow(Icons.warning_amber, 'Status',
                            'Location not set yet',
                            valueColor: Colors.orange),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Set / Update location button
                  if (widget.loginData['apartment_id'] != null)
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ApartmentLocationSetup(
                              apartmentId:
                                  widget.loginData['apartment_id'] as String,
                              existingData: _apartment,
                              onSaved: _loadApartment,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.location_on),
                        label: Text(_apartment?['location_set'] == true
                            ? 'Update Location'
                            : 'Set Apartment Location'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.orange.shade200),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.warning_amber,
                              color: Colors.orange, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                                'No apartment linked to this account.',
                                style: TextStyle(
                                    color: Colors.orange, fontSize: 13)),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _EditField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final TextInputType? keyboardType;

  const _EditField({
    required this.controller,
    required this.label,
    required this.icon,
    this.keyboardType,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: AppTheme.primary, size: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTheme.primary, width: 2),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SectionCard({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  color: AppTheme.primary)),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  const _InfoRow(this.icon, this.label, this.value, {this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppTheme.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style:
                        const TextStyle(color: Colors.grey, fontSize: 11)),
                Text(value,
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: valueColor ?? AppTheme.primary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
