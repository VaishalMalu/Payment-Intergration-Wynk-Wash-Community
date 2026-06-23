import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/supabase_config.dart';
import '../core/models/vehicle.dart';
import '../core/services/auth_service.dart';
import '../core/services/subscription_service.dart';
import '../core/services/vehicle_service.dart';
import '../core/theme/theme.dart';

class ResidentProfilePage extends StatefulWidget {
  const ResidentProfilePage({super.key});

  @override
  State<ResidentProfilePage> createState() => _ResidentProfilePageState();
}

class _ResidentProfilePageState extends State<ResidentProfilePage> {
  Map<String, dynamic>? _user;
  List<Vehicle> _vehicles = [];
  Map<String, String?> _subStatus = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final userId = AuthService().userId;
    if (userId == null) return;
    try {
      final userRes = await http.get(
        Uri.parse(
          '${SupabaseConfig.url}/rest/v1/users?id=eq.$userId&select=name,phone,flat_number,apartment_id',
        ),
        headers: {
          'apikey': SupabaseConfig.anonKey,
          'Authorization':
              'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
        },
      );
      if (userRes.statusCode == 200) {
        final list = jsonDecode(userRes.body) as List;
        if (list.isNotEmpty) {
          _user = list.first as Map<String, dynamic>;
        }
      }
      _vehicles = await VehicleService().getVehiclesForUser(userId);
      await _loadSubStatuses(userId);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadSubStatuses(String userId) async {
    try {
      final res = await http.get(
        Uri.parse(
          '${SupabaseConfig.url}/rest/v1/community_subscriptions'
          '?user_id=eq.$userId&select=id,vehicle_id,status,payment_id,provider_payment_id,payment_status&order=created_at.desc',
        ),
        headers: {
          'apikey': SupabaseConfig.anonKey,
          'Authorization':
              'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
        },
      );
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List;
        final map = <String, String?>{};

        // Find the most recent active subscription with no vehicle_id (legacy/unlinked)
        String? fallbackStatus;
        for (final s in list) {
          final m = s as Map<String, dynamic>;
          if (m['vehicle_id'] == null &&
              fallbackStatus == null &&
              SubscriptionService.isPaymentVerified(m)) {
            fallbackStatus = m['status'] as String?;
          }
        }

        for (final s in list) {
          final m = s as Map<String, dynamic>;
          final vid = m['vehicle_id'] as String?;
          if (vid != null &&
              !map.containsKey(vid) &&
              SubscriptionService.isPaymentVerified(m)) {
            map[vid] = m['status'] as String?;
          }
        }

        // For vehicles with no specific subscription, apply the fallback (legacy sub)
        if (fallbackStatus != null) {
          for (final v in _vehicles) {
            if (!map.containsKey(v.id)) {
              map[v.id] = fallbackStatus;
            }
          }
        }

        if (mounted) setState(() => _subStatus = map);
      }
    } catch (_) {}
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Logout'),
            content: const Text('Are you sure you want to log out?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Logout'),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('onboarding_complete');
    await prefs.remove('profile_complete');
    await AuthService().signOut();
    if (mounted) {
      Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
    }
  }

  Future<void> _deleteVehicle(Vehicle v) async {
    // Check if this vehicle has an active subscription
    bool hasActiveSub = false;
    try {
      final res = await http.get(
        Uri.parse(
          '${SupabaseConfig.url}/rest/v1/community_subscriptions'
          '?user_id=eq.${AuthService().userId}&status=eq.active&select=id,vehicle_id',
        ),
        headers: {
          'apikey': SupabaseConfig.anonKey,
          'Authorization':
              'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
        },
      );
      if (res.statusCode == 200) {
        final subs = jsonDecode(res.body) as List;
        // Has sub linked to this vehicle, or unlinked sub when this is the only vehicle
        hasActiveSub = subs.any(
          (s) =>
              (s as Map)['vehicle_id'] == v.id ||
              (s['vehicle_id'] == null && _vehicles.length == 1),
        );
      }
    } catch (_) {}

    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Remove Vehicle?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Remove ${v.license} (${v.brandName} ${v.carModel}) from your account?',
                ),
                if (hasActiveSub) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          color: Colors.red,
                          size: 18,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'This vehicle has an active subscription. Removing it will cancel the subscription.',
                            style: TextStyle(
                              color: Colors.red,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                ),
                child: Text(hasActiveSub ? 'Remove & Cancel Sub' : 'Remove'),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;
    try {
      // Cancel subscription first if needed
      if (hasActiveSub) {
        await SubscriptionService().cancelSubscriptionForVehicle(
          v.id,
          AuthService().userId!,
        );
        // If last vehicle, cancel all unlinked subs too
        if (_vehicles.length == 1) {
          await SubscriptionService().cancelAllActiveSubscriptions(
            AuthService().userId!,
          );
        }
      }
      await VehicleService().deleteVehicle(v.id);
      final userId = AuthService().userId;
      if (userId != null) {
        _vehicles = await VehicleService().getVehiclesForUser(userId);
        await _loadSubStatuses(userId);
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _showAddVehicleSheet({Vehicle? editing}) {
    final aptId = _user?['apartment_id'] as String? ?? '';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder:
          (_) => _AddVehicleSheet(
            apartmentId: aptId,
            editing: editing,
            onSaved: (_) async {
              setState(() => _loading = true);
              final userId = AuthService().userId;
              if (userId != null) {
                _vehicles = await VehicleService().getVehiclesForUser(userId);
                await _loadSubStatuses(userId);
              }
              if (mounted) setState(() => _loading = false);
            },
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      body:
          _loading
              ? const Center(child: CircularProgressIndicator())
              : CustomScrollView(
                slivers: [
                  SliverAppBar(
                    expandedHeight: 180,
                    pinned: true,
                    backgroundColor: AppTheme.primary,
                    flexibleSpace: FlexibleSpaceBar(
                      background: Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xFF2A4371), Color(0xFF01102B)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        child: SafeArea(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const SizedBox(height: 20),
                              CircleAvatar(
                                radius: 36,
                                backgroundColor: Colors.white.withAlpha(30),
                                child: Text(
                                  (_user?['name'] as String? ?? 'R')
                                      .substring(0, 1)
                                      .toUpperCase(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 28,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _user?['name'] as String? ?? '—',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                _user?['phone'] as String? ?? '',
                                style: const TextStyle(
                                  color: Colors.white60,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    actions: [
                      IconButton(
                        icon: const Icon(Icons.logout, color: Colors.white),
                        tooltip: 'Logout',
                        onPressed: _logout,
                      ),
                    ],
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.all(20),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        // Details card
                        _SectionCard(
                          title: 'My Details',
                          children: [
                            _InfoRow(
                              Icons.door_front_door_outlined,
                              'Flat Number',
                              _user?['flat_number'] as String? ?? '—',
                            ),
                            _InfoRow(
                              Icons.phone_outlined,
                              'Phone',
                              _user?['phone'] as String? ?? '—',
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),

                        // Vehicles header
                        Row(
                          children: [
                            Text(
                              'My Vehicles (${_vehicles.length})',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                color: AppTheme.primary,
                              ),
                            ),
                            const Spacer(),
                            TextButton.icon(
                              onPressed: () => _showAddVehicleSheet(),
                              icon: const Icon(Icons.add, size: 16),
                              label: const Text('Add Car'),
                              style: TextButton.styleFrom(
                                foregroundColor: AppTheme.accent,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        if (_vehicles.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.grey.shade200),
                            ),
                            child: const Center(
                              child: Text(
                                'No vehicles added yet',
                                style: TextStyle(color: Colors.grey),
                              ),
                            ),
                          )
                        else
                          ..._vehicles.map(
                            (v) => _ProfileVehicleCard(
                              vehicle: v,
                              subStatus: _subStatus[v.id],
                              onEdit: () => _showAddVehicleSheet(editing: v),
                              onDelete: () => _deleteVehicle(v),
                              onSubscribe:
                                  () => Navigator.pushNamed(
                                    context,
                                    '/subscription/plans',
                                    arguments: v.id,
                                  ).then((_) async {
                                    final userId = AuthService().userId;
                                    if (userId != null) {
                                      _vehicles = await VehicleService()
                                          .getVehiclesForUser(userId);
                                      await _loadSubStatuses(userId);
                                      if (mounted) setState(() {});
                                    }
                                  }),
                            ),
                          ),

                        const SizedBox(height: 32),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton.icon(
                            onPressed: () =>
                                Navigator.pushNamed(context, '/support'),
                            icon: const Icon(Icons.support_agent_outlined),
                            label: const Text(
                              'Contact Support',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: OutlinedButton.icon(
                            onPressed: _logout,
                            icon: const Icon(
                              Icons.logout,
                              color: Colors.redAccent,
                            ),
                            label: const Text(
                              'Logout',
                              style: TextStyle(
                                color: Colors.redAccent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Colors.redAccent),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                      ]),
                    ),
                  ),
                ],
              ),
    );
  }
}

// ── Profile vehicle card ──────────────────────────────────────────────────────

class _ProfileVehicleCard extends StatelessWidget {
  final Vehicle vehicle;
  final String? subStatus;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onSubscribe;

  const _ProfileVehicleCard({
    required this.vehicle,
    required this.subStatus,
    required this.onEdit,
    required this.onDelete,
    required this.onSubscribe,
  });

  @override
  Widget build(BuildContext context) {
    final hasActive = subStatus == 'active';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasActive ? Colors.green.shade200 : Colors.grey.shade200,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(8),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.accent.withAlpha(20),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.directions_car,
                  color: AppTheme.accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      vehicle.license,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: AppTheme.primary,
                      ),
                    ),
                    Text(
                      '${vehicle.brandName} ${vehicle.carModel} · ${vehicle.vehicleType}',
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(
                  Icons.edit_outlined,
                  size: 18,
                  color: Colors.grey,
                ),
                onPressed: onEdit,
                tooltip: 'Edit',
              ),
              IconButton(
                icon: const Icon(
                  Icons.delete_outline,
                  size: 18,
                  color: Colors.redAccent,
                ),
                onPressed: onDelete,
                tooltip: 'Delete',
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color:
                      hasActive ? Colors.green.shade50 : Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  hasActive
                      ? '✓ Active subscription'
                      : subStatus == 'expired'
                      ? 'Subscription expired'
                      : 'No subscription',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color:
                        hasActive
                            ? Colors.green.shade700
                            : Colors.orange.shade700,
                  ),
                ),
              ),
              const Spacer(),
              if (!hasActive)
                TextButton.icon(
                  onPressed: onSubscribe,
                  icon: const Icon(Icons.add_circle_outline, size: 16),
                  label: Text(subStatus == 'expired' ? 'Renew' : 'Subscribe'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.accent,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Add / Edit vehicle sheet (reused from onboarding) ────────────────────────

class _AddVehicleSheet extends StatefulWidget {
  final String apartmentId;
  final Vehicle? editing;
  final void Function(Vehicle) onSaved;

  const _AddVehicleSheet({
    required this.apartmentId,
    required this.onSaved,
    this.editing,
  });

  @override
  State<_AddVehicleSheet> createState() => _AddVehicleSheetState();
}

class _AddVehicleSheetState extends State<_AddVehicleSheet> {
  final _licenseCtrl = TextEditingController();
  final _brandCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();
  String _vehicleType = 'HATCHBACK';
  bool _saving = false;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    if (_isEditing) {
      _licenseCtrl.text = widget.editing!.license;
      _brandCtrl.text = widget.editing!.brandName;
      _modelCtrl.text = widget.editing!.carModel;
      _vehicleType = widget.editing!.vehicleType;
    }
  }

  @override
  void dispose() {
    _licenseCtrl.dispose();
    _brandCtrl.dispose();
    _modelCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final license = _licenseCtrl.text.trim().toUpperCase();
    if (license.isEmpty) {
      _snack('Enter a license plate');
      return;
    }
    if (_brandCtrl.text.trim().isEmpty) {
      _snack('Enter brand name');
      return;
    }

    setState(() => _saving = true);
    try {
      if (_isEditing) {
        final res = await http.patch(
          Uri.parse(
            '${SupabaseConfig.url}/rest/v1/vehicles?id=eq.${widget.editing!.id}',
          ),
          headers: {
            'Content-Type': 'application/json',
            'apikey': SupabaseConfig.anonKey,
            'Authorization':
                'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
            'Prefer': 'return=minimal',
          },
          body: jsonEncode({
            'vehicle_type': _vehicleType,
            'brand_name': _brandCtrl.text.trim(),
            'car_model': _modelCtrl.text.trim(),
          }),
        );
        if (res.statusCode != 200 && res.statusCode != 204) {
          throw Exception('Failed to update (${res.statusCode})');
        }
        final updated = Vehicle(
          id: widget.editing!.id,
          userId: widget.editing!.userId,
          vehicleType: _vehicleType,
          brandName: _brandCtrl.text.trim(),
          carModel: _modelCtrl.text.trim(),
          license: widget.editing!.license,
          status: widget.editing!.status,
        );
        if (mounted) {
          Navigator.pop(context);
          widget.onSaved(updated);
        }
      } else {
        final v = await VehicleService().addVehicle(
          apartmentId: widget.apartmentId,
          userId: AuthService().userId!,
          license: license,
          vehicleType: _vehicleType,
          brandName: _brandCtrl.text.trim(),
          carModel: _modelCtrl.text.trim(),
        );
        if (mounted) {
          Navigator.pop(context);
          widget.onSaved(v);
        }
      }
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      print('[AddVehicle] error: $msg');
      if (mounted) {
        showDialog(
          context: context,
          builder:
              (_) => AlertDialog(
                title: const Text('Failed to add vehicle'),
                content: Text(msg),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('OK'),
                  ),
                ],
              ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _snack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.redAccent : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 32,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  _isEditing ? 'Edit Vehicle' : 'Add Vehicle',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _vehicleType,
              decoration: const InputDecoration(labelText: 'Vehicle Type'),
              items:
                  ['HATCHBACK', 'SEDAN', 'SUV']
                      .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                      .toList(),
              onChanged: (v) => setState(() => _vehicleType = v!),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _licenseCtrl,
              textCapitalization: TextCapitalization.characters,
              enabled: !_isEditing,
              decoration: InputDecoration(
                labelText: 'License Plate *',
                hintText: 'e.g. TN09AB1234',
                prefixIcon: const Icon(Icons.directions_car_outlined),
                filled: true,
                fillColor: _isEditing ? Colors.grey.shade100 : Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _brandCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Brand *',
                hintText: 'e.g. Maruti, Hyundai',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _modelCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Model',
                hintText: 'e.g. Swift, Creta',
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                child:
                    _saving
                        ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                        : Text(
                          _isEditing ? 'Save Changes' : 'Add Vehicle',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Shared widgets ──────────────────────────────────────────────────────────── ────────────────────────────────────────────────────────────

class _SectionCard extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _SectionCard({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
              color: AppTheme.primary,
            ),
          ),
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
  const _InfoRow(this.icon, this.label, this.value);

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
                Text(
                  label,
                  style: const TextStyle(color: Colors.grey, fontSize: 11),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: AppTheme.primary,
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
