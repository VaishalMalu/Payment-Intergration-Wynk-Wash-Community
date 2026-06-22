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

class VehicleRegistrationPage extends StatefulWidget {
  final String apartmentId;
  final VoidCallback onContinue;

  const VehicleRegistrationPage({
    super.key,
    required this.apartmentId,
    required this.onContinue,
  });

  @override
  State<VehicleRegistrationPage> createState() => _VehicleRegistrationPageState();
}

class _VehicleRegistrationPageState extends State<VehicleRegistrationPage> {
  List<Vehicle> _vehicles = [];
  // vehicleId → subscription status string (or null if none)
  Map<String, String?> _subStatus = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadVehicles();
  }

  Future<void> _loadVehicles() async {
    setState(() => _loading = true);
    try {
      final userId = AuthService().userId;
      if (userId != null) {
        final v = await VehicleService().getVehiclesForUser(userId);
        setState(() => _vehicles = v);
        await _loadSubStatuses(userId);
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadSubStatuses(String userId) async {
    // Fetch all subscriptions for this user
    try {
      final res = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/community_subscriptions'
            '?user_id=eq.$userId&select=id,vehicle_id,status,payment_id,provider_payment_id,payment_status&order=created_at.desc'),
        headers: {
          'apikey': SupabaseConfig.anonKey,
          'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
        },
      );
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List;
        final map = <String, String?>{};

        // Legacy: most recent sub with no vehicle_id applies to all unlinked vehicles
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

        // Apply fallback to vehicles with no specific subscription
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

  void _showAddVehicleSheet({Vehicle? editing}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _AddVehicleSheet(
        apartmentId: widget.apartmentId,
        editing: editing,
        onSaved: (v) async {
          await _loadVehicles();
          if (!mounted) return;
          // After adding a new vehicle, prompt subscription
          if (editing == null) {
            _promptSubscribe(v);
          }
        },
      ),
    );
  }

  void _promptSubscribe(Vehicle v) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Subscribe for this car?'),
        content: Text('Add a wash subscription for ${v.license}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Later'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pushNamed(context, '/subscription/plans',
                  arguments: v.id);
            },
            child: const Text('Subscribe'),
          ),
        ],
      ),
    );
  }

  bool get _hasVerifiedSubscription =>
      _subStatus.values.any((s) => s == 'active');

  String? get _firstUnsubscribedVehicleId {
    for (final v in _vehicles) {
      if (_subStatus[v.id] != 'active') return v.id;
    }
    return _vehicles.isNotEmpty ? _vehicles.first.id : null;
  }

  Future<void> _finishOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_complete', true);
    if (mounted) {
      Navigator.of(context).pushNamedAndRemoveUntil('/home', (_) => false);
    }
  }

  void _goToSubscribe() {
    final vehicleId = _firstUnsubscribedVehicleId;
    Navigator.pushNamed(
      context,
      '/subscription/plans',
      arguments: vehicleId,
    ).then((_) => _loadVehicles());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Your Vehicles')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Register your cars',
                            style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.primary)),
                        const SizedBox(height: 6),
                        const Text(
                            'Each car needs its own wash subscription',
                            style: TextStyle(color: Colors.grey, fontSize: 14)),
                        const SizedBox(height: 24),

                        if (_vehicles.isEmpty)
                          Center(
                            child: Column(children: [
                              const SizedBox(height: 32),
                              Icon(Icons.directions_car_outlined,
                                  size: 64, color: Colors.grey.shade300),
                              const SizedBox(height: 12),
                              const Text('No vehicles yet',
                                  style: TextStyle(color: Colors.grey)),
                              const SizedBox(height: 24),
                            ]),
                          )
                        else
                          ..._vehicles.map((v) => _VehicleCard(
                                vehicle: v,
                                subStatus: _subStatus[v.id],
                                onEdit: () => _showAddVehicleSheet(editing: v),
                                onSubscribe: () => Navigator.pushNamed(
                                    context, '/subscription/plans',
                                    arguments: v.id).then((_) => _loadVehicles()),
                              )),

                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => _showAddVehicleSheet(),
                            icon: const Icon(Icons.add),
                            label: const Text('Add Vehicle'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                  child: SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton(
                      onPressed: _vehicles.isEmpty
                          ? null
                          : _hasVerifiedSubscription
                              ? _finishOnboarding
                              : _goToSubscribe,
                      child: Text(
                        _vehicles.isEmpty
                            ? 'Add a vehicle to continue'
                            : _hasVerifiedSubscription
                                ? 'Continue to Home'
                                : 'Subscribe to Continue',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

// ── Vehicle card ─────────────────────────────────────────────────────────────

class _VehicleCard extends StatelessWidget {
  final Vehicle vehicle;
  final String? subStatus;
  final VoidCallback onEdit;
  final VoidCallback onSubscribe;

  const _VehicleCard({
    required this.vehicle,
    required this.subStatus,
    required this.onEdit,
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
            color: hasActive
                ? Colors.green.shade200
                : Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withAlpha(8),
              blurRadius: 6,
              offset: const Offset(0, 2))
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
                child: const Icon(Icons.directions_car,
                    color: AppTheme.accent, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(vehicle.license,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: AppTheme.primary)),
                    Text(
                        '${vehicle.brandName} ${vehicle.carModel} · ${vehicle.vehicleType}',
                        style: const TextStyle(
                            color: Colors.grey, fontSize: 12)),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.edit_outlined,
                    size: 18, color: Colors.grey),
                onPressed: onEdit,
                tooltip: 'Edit',
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: hasActive
                      ? Colors.green.shade50
                      : Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  hasActive
                      ? '✓ Subscribed'
                      : subStatus == 'expired'
                          ? 'Expired'
                          : 'No subscription',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: hasActive
                          ? Colors.green.shade700
                          : Colors.orange.shade700),
                ),
              ),
              const Spacer(),
              if (!hasActive)
                TextButton.icon(
                  onPressed: onSubscribe,
                  icon: const Icon(Icons.add_circle_outline, size: 16),
                  label: Text(
                      subStatus == 'expired' ? 'Renew' : 'Subscribe'),
                  style: TextButton.styleFrom(
                      foregroundColor: AppTheme.accent,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Add / Edit vehicle bottom sheet ──────────────────────────────────────────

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
    if (license.isEmpty) { _snack('Enter a license plate'); return; }
    if (_brandCtrl.text.trim().isEmpty) { _snack('Enter brand name'); return; }

    setState(() => _saving = true);
    try {
      if (_isEditing) {
        await _updateVehicle(widget.editing!.id);
        final updated = Vehicle(
          id: widget.editing!.id,
          userId: widget.editing!.userId,
          vehicleType: _vehicleType,
          brandName: _brandCtrl.text.trim(),
          carModel: _modelCtrl.text.trim(),
          license: license,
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
      _snack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _updateVehicle(String vehicleId) async {
    final res = await http.patch(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/vehicles?id=eq.$vehicleId'),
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
        'license': _licenseCtrl.text.trim().toUpperCase(),
      }),
    );
    if (res.statusCode != 200 && res.statusCode != 204) {
      throw Exception('Failed to update vehicle (${res.statusCode})');
    }
  }

  void _snack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: isError ? Colors.redAccent : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 24,
          bottom: MediaQuery.of(context).viewInsets.bottom + 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(_isEditing ? 'Edit Vehicle' : 'Add Vehicle',
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.primary)),
              const Spacer(),
              IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context)),
            ],
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            value: _vehicleType,
            decoration: const InputDecoration(labelText: 'Vehicle Type'),
            items: ['HATCHBACK', 'SEDAN', 'SUV']
                .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                .toList(),
            onChanged: (v) => setState(() => _vehicleType = v!),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _licenseCtrl,
            textCapitalization: TextCapitalization.characters,
            enabled: !_isEditing, // license plate is immutable after creation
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
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2))
                  : Text(_isEditing ? 'Save Changes' : 'Add Vehicle',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }
}
