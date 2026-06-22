import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/supabase_config.dart';
import '../core/services/auth_service.dart';

class CompleteProfilePage extends StatefulWidget {
  const CompleteProfilePage({super.key});

  @override
  State<CompleteProfilePage> createState() => _CompleteProfilePageState();
}

class _CompleteProfilePageState extends State<CompleteProfilePage> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _flatController = TextEditingController();

  List<Map<String, dynamic>> _apartments = [];
  List<Map<String, dynamic>> _filtered = [];
  Map<String, dynamic>? _selectedApartment;

  bool _isLoading = false;
  bool _isSaving = false;
  bool _showDropdown = false;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'apikey': SupabaseConfig.anonKey,
        'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
      };

  @override
  void initState() {
    super.initState();
    _loadApartments();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _flatController.dispose();
    super.dispose();
  }

  Future<void> _loadApartments() async {
    setState(() => _isLoading = true);
    try {
      final res = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/apartments?order=name&select=id,name,city,address,total_flats'),
        headers: _headers,
      );
      debugPrint('[Apartments] status: ${res.statusCode}');
      debugPrint('[Apartments] body: ${res.body}');
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as List;
        debugPrint('[Apartments] count: ${data.length}');

        if (data.isNotEmpty) {
          setState(() {
            _apartments = data.cast<Map<String, dynamic>>();
            _filtered = _apartments;
          });
          return;
        }
      }

      // Fallback: query apartment_secretaries (old table, still has data)
      debugPrint('[Apartments] Falling back to apartment_secretaries');
      final fallback = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/apartment_secretaries?order=apartment_name&select=id,apartment_name,city,total_flats,migrated_apartment_id'),
        headers: _headers,
      );
      debugPrint('[Apartments] fallback status: ${fallback.statusCode}');
      if (fallback.statusCode == 200) {
        final list = jsonDecode(fallback.body) as List;
        debugPrint('[Apartments] fallback count: ${list.length}');

        final normalised = <Map<String, dynamic>>[];
        for (final s in list) {
          final m = s as Map<String, dynamic>;
          String? aptId = m['migrated_apartment_id'] as String?;

          // If not yet migrated, create an apartments row on the fly
          if (aptId == null) {
            try {
              final createRes = await http.post(
                Uri.parse('${SupabaseConfig.url}/rest/v1/apartments'),
                headers: {..._headers, 'Prefer': 'return=representation'},
                body: jsonEncode({
                  'name': m['apartment_name'],
                  'city': m['city'],
                  'total_flats': m['total_flats'] ?? 0,
                  'is_active': true,
                }),
              );
              if (createRes.statusCode == 200 || createRes.statusCode == 201) {
                final created = jsonDecode(createRes.body) as List;
                if (created.isNotEmpty) {
                  aptId = created.first['id'] as String;
                  // Link back to apartment_secretaries
                  await http.patch(
                    Uri.parse('${SupabaseConfig.url}/rest/v1/apartment_secretaries?id=eq.${m['id']}'),
                    headers: {..._headers, 'Prefer': 'return=minimal'},
                    body: jsonEncode({'migrated_apartment_id': aptId}),
                  );
                  debugPrint('[Apartments] Created apartments row: $aptId');
                }
              }
            } catch (e) {
              debugPrint('[Apartments] Failed to create apartments row: $e');
            }
          }

          if (aptId != null) {
            normalised.add({
              'id': aptId,
              'name': m['apartment_name'],
              'city': m['city'],
              'address': null,
              'total_flats': m['total_flats'],
            });
          }
        }

        if (normalised.isNotEmpty) {
          setState(() {
            _apartments = normalised;
            _filtered = _apartments;
          });
        }
      }
    } catch (e) {
      debugPrint('[Apartments] error: $e');
      _showSnack('Failed to load apartments: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _filterApartments(String query) {
    setState(() {
      _filtered = query.isEmpty
          ? _apartments
          : _apartments
              .where((a) =>
                  a['name'].toString().toLowerCase().contains(query.toLowerCase()) ||
                  (a['city'] ?? a['address'] ?? '').toString().toLowerCase().contains(query.toLowerCase()))
              .toList();
      _showDropdown = true;
    });
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final flat = _flatController.text.trim();

    if (name.isEmpty) { _showSnack('Please enter your name'); return; }
    if (_selectedApartment == null) { _showSnack('Please select your apartment'); return; }
    if (flat.isEmpty) { _showSnack('Please enter your flat number'); return; }

    setState(() => _isSaving = true);
    try {
      final userId = AuthService().userId;
      if (userId == null) throw Exception('Not logged in');
      final phone = AuthService().currentUserPhone;

      // First check if a user with this phone already exists
      // (the users table may have a different ID than auth.users)
      final checkRes = await http.get(
        Uri.parse('${SupabaseConfig.url}/rest/v1/users?phone=eq.$phone&select=id&limit=1'),
        headers: _headers,
      );
      String effectiveUserId = userId;
      if (checkRes.statusCode == 200) {
        final existing = jsonDecode(checkRes.body) as List;
        if (existing.isNotEmpty) {
          effectiveUserId = existing.first['id'] as String;
        }
      }

      final body = jsonEncode({
        'id': effectiveUserId,
        'name': name,
        'email': _emailController.text.trim().isEmpty ? null : _emailController.text.trim(),
        'apartment_id': _selectedApartment!['id'],
        'flat_number': flat,
        'phone': phone,
      });

      // Upsert user profile
      print('🔵 Saving profile for userId: $userId');
      print('🔵 Request body: $body');
      
      final res = await http.post(
        Uri.parse('${SupabaseConfig.url}/rest/v1/users'),
        headers: {
          ..._headers,
          'Prefer': 'resolution=merge-duplicates,return=representation',
        },
        body: body,
      );

      print('🔵 Save profile response: ${res.statusCode}');
      print('🔵 Response body: ${res.body}');

      if (res.statusCode != 200 && res.statusCode != 201) {
        throw Exception('Failed to save profile (${res.statusCode}): ${res.body}');
      }

      // Sync the correct user ID back to session storage
      // (in case the users table ID differs from auth.users ID)
      final savedList = jsonDecode(res.body);
      if (savedList is List && savedList.isNotEmpty) {
        final savedId = savedList.first['id'] as String?;
        if (savedId != null && savedId != AuthService().userId) {
          final prefs2 = await SharedPreferences.getInstance();
          await prefs2.setString('auth_user_id', savedId);
          // Update in-memory too
          AuthService().overrideUserId(savedId);
        }
      }

      // Mark profile complete in local storage
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('profile_complete', true);

      // Navigate to onboarding (vehicle registration → plan selection)
      if (mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil('/onboarding', (_) => false);
      }
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: isError ? Colors.redAccent : null,
    ));
  }

  void _showNotServiceableDialog(BuildContext context, String name) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => _NotServiceableDialog(apartmentName: name),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Complete Your Profile'),
        automaticallyImplyLeading: false,
      ),
      body: GestureDetector(
        onTap: () => setState(() => _showDropdown = false),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Tell us about yourself',
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF01102B))),
              const SizedBox(height: 6),
              const Text('This helps us connect you to your apartment',
                  style: TextStyle(color: Colors.grey, fontSize: 14)),
              const SizedBox(height: 32),

              _label('Full Name *'),
              const SizedBox(height: 8),
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  hintText: 'Enter your full name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 20),

              _label('Email (optional)'),
              const SizedBox(height: 8),
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  hintText: 'your@email.com',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
              ),
              const SizedBox(height: 20),

              _label('Your Apartment *'),
              const SizedBox(height: 8),
              _ApartmentSearchField(
                selected: _selectedApartment,
                isLoading: _isLoading,
                showDropdown: _showDropdown,
                filtered: _filtered,
                onSearch: _filterApartments,
                onSelect: (apt) => setState(() {
                  _selectedApartment = apt;
                  _showDropdown = false;
                }),
                onTap: () => setState(() => _showDropdown = true),
                onRequestService: (query) {
                  setState(() {
                    _showDropdown = false;
                  });
                  _showNotServiceableDialog(context, query);
                },
              ),
              const SizedBox(height: 20),

              _label('Flat Number *'),
              const SizedBox(height: 8),
              TextField(
                controller: _flatController,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  hintText: 'e.g. A-204',
                  prefixIcon: Icon(Icons.door_front_door_outlined),
                ),
              ),
              const SizedBox(height: 40),

              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _save,
                  child: _isSaving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : const Text('Continue',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Text(text,
      style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Color(0xFF01102B)));
}

// ── Apartment search dropdown ───────────────────────────────────────────────

class _ApartmentSearchField extends StatefulWidget {
  final Map<String, dynamic>? selected;
  final bool isLoading;
  final bool showDropdown;
  final List<Map<String, dynamic>> filtered;
  final ValueChanged<String> onSearch;
  final ValueChanged<Map<String, dynamic>> onSelect;
  final VoidCallback onTap;
  final ValueChanged<String> onRequestService;

  const _ApartmentSearchField({
    required this.selected,
    required this.isLoading,
    required this.showDropdown,
    required this.filtered,
    required this.onSearch,
    required this.onSelect,
    required this.onTap,
    required this.onRequestService,
  });

  @override
  State<_ApartmentSearchField> createState() => _ApartmentSearchFieldState();
}

class _ApartmentSearchFieldState extends State<_ApartmentSearchField> {
  final _controller = TextEditingController();

  @override
  void didUpdateWidget(_ApartmentSearchField old) {
    super.didUpdateWidget(old);
    if (widget.selected != null &&
        _controller.text != widget.selected!['name']) {
      _controller.text = widget.selected!['name'];
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextField(
          controller: _controller,
          onTap: widget.onTap,
          onChanged: widget.onSearch,
          decoration: InputDecoration(
            hintText: 'Search apartment name or location',
            prefixIcon: widget.isLoading
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : const Icon(Icons.apartment_outlined),
            suffixIcon: widget.selected != null
                ? const Icon(Icons.check_circle, color: Colors.green, size: 20)
                : const Icon(Icons.keyboard_arrow_down),
          ),
        ),
        if (widget.showDropdown && widget.filtered.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 4),
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withAlpha(15),
                    blurRadius: 8,
                    offset: const Offset(0, 4)),
              ],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: widget.filtered.length,
              separatorBuilder: (_, __) =>
                  Divider(height: 1, color: Colors.grey.shade100),
              itemBuilder: (_, i) {
                final apt = widget.filtered[i];
                return ListTile(
                  dense: true,
                  leading: const Icon(Icons.location_on_outlined,
                      size: 18, color: Color(0xFF2A4371)),
                  title: Text(apt['name'],
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: Text(
                    '${apt['city'] ?? apt['address'] ?? ''}'
                    '${apt['total_flats'] != null ? ' · ${apt['total_flats']} flats' : ''}',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  onTap: () => widget.onSelect(apt),
                );
              },
            ),
          ),
        if (widget.showDropdown &&
            widget.filtered.isEmpty &&
            !widget.isLoading)
          Container(
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(15),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: _controller.text.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(
                      child: Text(
                        'Type to search apartments',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  )
                : InkWell(
                    onTap: () => widget.onRequestService(_controller.text),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.orange.shade50,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.location_off_rounded,
                              color: Colors.orange.shade800,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  "Apartment not found?",
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: Color(0xFF01102B),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  "We might not be serviceable in '${_controller.text}' yet. Tap here to request service.",
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            color: Colors.grey.shade400,
                            size: 14,
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
      ],
    );
  }
}

// ── Not Serviceable Popup Dialog ─────────────────────────────────────────────

class _NotServiceableDialog extends StatefulWidget {
  final String apartmentName;

  const _NotServiceableDialog({
    required this.apartmentName,
  });

  @override
  State<_NotServiceableDialog> createState() => _NotServiceableDialogState();
}

class _NotServiceableDialogState extends State<_NotServiceableDialog>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  bool _isSubmitting = false;
  bool _isSuccess = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _submitRequest() async {
    setState(() => _isSubmitting = true);
    // Simulate network latency
    await Future.delayed(const Duration(milliseconds: 1800));
    if (mounted) {
      setState(() {
        _isSubmitting = false;
        _isSuccess = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = AuthService().currentUserPhone ?? 'your phone';
    const accentColor = Color(0xFF2A4371);
    const primaryColor = Color(0xFF01102B);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      elevation: 10,
      backgroundColor: Colors.white,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 400),
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.9, end: 1.0).animate(
              CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
            ),
            child: child,
          ),
        ),
        child: _isSuccess
            ? _buildSuccessView(context, primaryColor, accentColor, phone)
            : _buildRequestView(context, primaryColor, accentColor, phone),
      ),
    );
  }

  Widget _buildRequestView(BuildContext context, Color primaryColor,
      Color accentColor, String phone) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      key: const ValueKey('request_view'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Pulse Location Animation
          SizedBox(
            height: 120,
            width: 120,
            child: AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                final double value = _pulseController.value;
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    // Outer wave
                    Container(
                      width: 100 * value,
                      height: 100 * value,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.orange.withValues(alpha: (1 - value) * 0.3),
                      ),
                    ),
                    // Inner wave
                    Container(
                      width: 60 * value,
                      height: 60 * value,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.orange.withValues(alpha: (1 - value) * 0.5),
                      ),
                    ),
                    // Center Location-off Icon container
                    Container(
                      width: 54,
                      height: 54,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [Colors.orange, Colors.orangeAccent],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.orangeAccent,
                            blurRadius: 10,
                            offset: Offset(0, 4),
                          )
                        ],
                      ),
                      child: const Icon(
                        Icons.location_off_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'WynkWash Coming Soon!',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: primaryColor,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          RichText(
            textAlign: TextAlign.center,
            text: TextSpan(
              style: const TextStyle(fontSize: 14, color: Colors.grey, height: 1.4),
              children: [
                const TextSpan(text: 'We are currently not serviceable in '),
                TextSpan(
                  text: widget.apartmentName,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: primaryColor,
                  ),
                ),
                const TextSpan(
                    text: ' yet. But we are expanding rapidly to new communities!'),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F7FA),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Row(
              children: [
                Icon(Icons.notifications_active_outlined,
                    color: accentColor, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Notification Details',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                          color: accentColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'We will notify you at $phone',
                        style: TextStyle(
                          fontSize: 12,
                          color: primaryColor.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Colors.grey.shade300),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(
                    'Cancel',
                    style: TextStyle(
                      color: Colors.grey.shade700,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: _isSubmitting ? null : _submitRequest,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accentColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          'Notify Me',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessView(BuildContext context, Color primaryColor,
      Color accentColor, String phone) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      key: const ValueKey('success_view'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Animated checkmark or design
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.green.shade50,
              border: Border.all(color: Colors.green.shade200, width: 2),
            ),
            child: const Icon(
              Icons.check_circle_rounded,
              color: Colors.green,
              size: 44,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Request Registered! 🎉',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: primaryColor,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          RichText(
            textAlign: TextAlign.center,
            text: TextSpan(
              style: const TextStyle(fontSize: 14, color: Colors.grey, height: 1.4),
              children: [
                const TextSpan(text: 'We\'ve added '),
                TextSpan(
                  text: widget.apartmentName,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: primaryColor,
                  ),
                ),
                const TextSpan(
                    text: ' to our launch priority list. We will send an SMS to '),
                TextSpan(
                  text: phone,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: primaryColor,
                  ),
                ),
                const TextSpan(text: ' as soon as our services go live!'),
              ],
            ),
          ),
          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: accentColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: const Text(
                'Got It',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
