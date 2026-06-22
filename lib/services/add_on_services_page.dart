import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/models/service_model.dart';
import '../core/models/vehicle.dart';
import '../core/services/auth_service.dart';
import '../core/services/payment_service.dart';
import '../core/services/service_catalog_service.dart';
import '../core/services/vehicle_service.dart';
import '../core/theme/theme.dart';

class AddOnServicesPage extends StatefulWidget {
  final Map<String, dynamic> booking;

  const AddOnServicesPage({super.key, required this.booking});

  @override
  State<AddOnServicesPage> createState() => _AddOnServicesPageState();
}

class _AddOnServicesPageState extends State<AddOnServicesPage> {
  List<ServiceModel> _services = [];
  List<Vehicle> _userVehicles = [];
  bool _loading = true;
  bool _isProcessing = false;

  ServiceModel? _selectedService;
  final List<String> _selectedVehicleIds = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final userId = AuthService().userId;
      if (userId == null) return;

      final results = await Future.wait([
        ServiceCatalogService().getActiveServices().catchError((_) => <ServiceModel>[]),
        VehicleService().getVehiclesForUser(userId).catchError((_) => <Vehicle>[]),
      ]);

      if (mounted) {
        setState(() {
          _services = results[0] as List<ServiceModel>;
          _userVehicles = results[1] as List<Vehicle>;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  // Gets the Vehicle objects that are part of this booking
  List<Vehicle> get _bookingVehicles {
    final bookingVehsRaw = widget.booking['vehicles'];
    if (bookingVehsRaw is! List) return [];
    
    final List<Vehicle> list = [];
    for (final raw in bookingVehsRaw) {
      final vId = raw['vehicle_id'] as String?;
      if (vId != null) {
        final match = _userVehicles.firstWhere(
          (v) => v.id == vId,
          orElse: () => Vehicle(
            id: vId,
            userId: '',
            vehicleType: 'SEDAN',
            brandName: 'Unknown',
            carModel: 'Vehicle',
            license: 'License Pending',
            status: 'ACTIVE',
          ),
        );
        list.add(match);
      }
    }
    return list;
  }

  // Returns list of vehicles that do NOT already have this service in this booking
  List<Vehicle> _getEligibleVehiclesFor(ServiceModel service) {
    final bookingVehsRaw = widget.booking['vehicles'];
    if (bookingVehsRaw is! List) return [];

    final eligible = <Vehicle>[];
    for (final raw in bookingVehsRaw) {
      final vId = raw['vehicle_id'] as String?;
      final serviceIds = List<String>.from(raw['service_ids'] as List? ?? []);
      
      if (vId != null && !serviceIds.contains(service.id)) {
        final vehicleObj = _bookingVehicles.firstWhere(
          (v) => v.id == vId,
          orElse: () => Vehicle(
            id: vId,
            userId: '',
            vehicleType: 'SEDAN',
            brandName: 'Unknown',
            carModel: 'Vehicle',
            license: 'License Pending',
            status: 'ACTIVE',
          ),
        );
        eligible.add(vehicleObj);
      }
    }
    return eligible;
  }

  void _onServiceSelected(ServiceModel service) {
    final eligible = _getEligibleVehiclesFor(service);
    if (eligible.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This service is already added for all vehicles in this booking.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() {
      _selectedService = service;
      _selectedVehicleIds.clear();
      // Auto-select all eligible vehicles by default
      _selectedVehicleIds.addAll(eligible.map((v) => v.id));
    });
  }

  double get _addOnBaseAmount {
    if (_selectedService == null) return 0;
    return _selectedService!.basePrice * _selectedVehicleIds.length;
  }

  double get _addOnTax => _addOnBaseAmount * 0.18;
  double get _addOnTotalAmount => _addOnBaseAmount + _addOnTax;

  Future<void> _processAddOn() async {
    if (_selectedService == null || _selectedVehicleIds.isEmpty) return;

    setState(() => _isProcessing = true);
    final amountInPaise = (_addOnTotalAmount * 100).round();

    await PaymentService().initiatePayment(
      amountInPaise: amountInPaise,
      description: 'Add-on: ${_selectedService!.name}',
      onSuccess: (paymentId, _) async {
        try {
          // Fetch the latest resident_booking from DB
          final bookingId = widget.booking['id'] as String;
          final latestRes = await Supabase.instance.client
              .from('resident_booking')
              .select('vehicles, total_amount')
              .eq('id', bookingId)
              .maybeSingle();

          if (latestRes == null) {
            throw Exception('Booking not found in database.');
          }

          final currentVehicles = List<Map<String, dynamic>>.from(
            (latestRes['vehicles'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
          );
          final double currentTotal = double.tryParse(latestRes['total_amount']?.toString() ?? '0') ?? 0;

          // Update service IDs for selected vehicles in the JSON list
          for (var v in currentVehicles) {
            final vId = v['vehicle_id'] as String?;
            if (vId != null && _selectedVehicleIds.contains(vId)) {
              final sIds = List<String>.from(v['service_ids'] as List? ?? []);
              if (!sIds.contains(_selectedService!.id)) {
                sIds.add(_selectedService!.id);
              }
              v['service_ids'] = sIds;
            }
          }

          final double newTotal = currentTotal + _addOnTotalAmount;

          // Update DB
          await Supabase.instance.client
              .from('resident_booking')
              .update({
                'vehicles': currentVehicles,
                'total_amount': newTotal,
              })
              .eq('id', bookingId);

          if (mounted) {
            setState(() => _isProcessing = false);
            _showSuccessDialog();
          }
        } catch (e) {
          if (mounted) {
            setState(() => _isProcessing = false);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to update booking: $e'), backgroundColor: Colors.red),
            );
          }
        }
      },
      onFailure: (error) {
        if (mounted) {
          setState(() => _isProcessing = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Payment failed: $error'), backgroundColor: Colors.red),
          );
        }
      },
    );
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green, size: 28),
              SizedBox(width: 8),
              Text('Add-on Success'),
            ],
          ),
          content: Text(
            '"${_selectedService!.name}" has been successfully added to your service booking.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop(); // Dismiss dialog
                Navigator.of(this.context).pop(true); // Return to home and reload
              },
              child: const Text('OK', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  String _formatBookingTime() {
    final slotStart = widget.booking['slot_start'] as String?;
    final slotEnd = widget.booking['slot_end'] as String?;
    if (slotStart == null) return '';

    final d = DateTime.parse(slotStart).toLocal();
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    final h = d.hour > 12 ? d.hour - 12 : (d.hour == 0 ? 12 : d.hour);
    final m = d.minute.toString().padLeft(2, '0');
    final period = d.hour >= 12 ? 'PM' : 'AM';
    var text = '${d.day} ${months[d.month - 1]} · $h:$m $period';
    
    if (slotEnd != null) {
      final e = DateTime.parse(slotEnd).toLocal();
      final eh = e.hour > 12 ? e.hour - 12 : (e.hour == 0 ? 12 : e.hour);
      final em = e.minute.toString().padLeft(2, '0');
      final ep = e.hour >= 12 ? 'PM' : 'AM';
      text += ' – $eh:$em $ep';
    }
    return text;
  }

  @override
  Widget build(BuildContext context) {
    final bookingId = widget.booking['id'] as String? ?? '';
    final bookingRef = bookingId.isNotEmpty ? bookingId.split('-').first.toUpperCase() : '';

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Add-On Services'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Booking Info Header
                Container(
                  width: double.infinity,
                  color: Colors.white,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Booking #$bookingRef',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primary,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Upcoming',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.blue.shade700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Icons.event, size: 14, color: Colors.grey),
                          const SizedBox(width: 6),
                          Text(
                            _formatBookingTime(),
                            style: const TextStyle(fontSize: 13, color: Colors.grey),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.directions_car, size: 14, color: Colors.grey),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Booking vehicles: ${_bookingVehicles.map((v) => "${v.brandName} ${v.carModel} (${v.license})").join(", ")}',
                              style: const TextStyle(fontSize: 13, color: Colors.grey),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),

                // Services List Section
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _services.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, i) {
                      final service = _services[i];
                      final isSelected = _selectedService?.id == service.id;
                      final eligibleVehicles = _getEligibleVehiclesFor(service);
                      final isAlreadyAddedForAll = eligibleVehicles.isEmpty;

                      return GestureDetector(
                        onTap: isAlreadyAddedForAll ? null : () => _onServiceSelected(service),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isAlreadyAddedForAll ? Colors.grey.shade50 : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isSelected
                                  ? AppTheme.accent
                                  : isAlreadyAddedForAll
                                      ? Colors.grey.shade200
                                      : Colors.grey.shade200,
                              width: isSelected ? 2 : 1,
                            ),
                            boxShadow: [
                              if (isSelected)
                                BoxShadow(
                                  color: AppTheme.accent.withValues(alpha: 0.1),
                                  blurRadius: 8,
                                  offset: const Offset(0, 4),
                                )
                              else
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.02),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: isAlreadyAddedForAll
                                      ? Colors.grey.shade200
                                      : AppTheme.accent.withAlpha(20),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  Icons.auto_awesome,
                                  color: isAlreadyAddedForAll ? Colors.grey : AppTheme.accent,
                                  size: 24,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      service.name,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                        color: isAlreadyAddedForAll ? Colors.grey : AppTheme.primary,
                                      ),
                                    ),
                                    Text(
                                      service.description,
                                      style: const TextStyle(color: Colors.grey, fontSize: 11),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Text(
                                          '₹${service.basePrice.toStringAsFixed(0)}',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: isAlreadyAddedForAll ? Colors.grey : AppTheme.accent,
                                            fontSize: 15,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          '₹${service.mrp.toStringAsFixed(0)}',
                                          style: const TextStyle(
                                            decoration: TextDecoration.lineThrough,
                                            color: Colors.grey,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (isAlreadyAddedForAll)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.grey.shade200,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Text(
                                    'Added',
                                    style: TextStyle(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.bold),
                                  ),
                                )
                              else if (isSelected)
                                const Icon(Icons.check_circle, color: AppTheme.accent)
                              else
                                const Icon(Icons.add_circle_outline, color: Colors.grey),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // Selected Service & Vehicle Configuration Area
                if (_selectedService != null) ...[
                  Container(
                    color: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Apply to Vehicles:',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppTheme.primary),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _getEligibleVehiclesFor(_selectedService!).map((v) {
                            final isChecked = _selectedVehicleIds.contains(v.id);
                            return FilterChip(
                              label: Text('${v.brandName} ${v.carModel} (${v.license})'),
                              selected: isChecked,
                              onSelected: (bool selected) {
                                setState(() {
                                  if (selected) {
                                    _selectedVehicleIds.add(v.id);
                                  } else {
                                    // Must keep at least one vehicle selected
                                    if (_selectedVehicleIds.length > 1) {
                                      _selectedVehicleIds.remove(v.id);
                                    } else {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('At least one vehicle must be selected.')),
                                      );
                                    }
                                  }
                                });
                              },
                              selectedColor: AppTheme.accent.withAlpha(30),
                              checkmarkColor: AppTheme.accent,
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                ],

                // Checkout / Summary bottom bar
                if (_selectedService != null)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 10,
                          offset: const Offset(0, -4),
                        ),
                      ],
                    ),
                    child: SafeArea(
                      top: false,
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${_selectedService!.name} (x${_selectedVehicleIds.length})',
                                    style: const TextStyle(fontSize: 13, color: Colors.grey),
                                  ),
                                  Text(
                                    'Total: ₹${_addOnTotalAmount.toStringAsFixed(0)} (incl. 18% GST)',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                              ElevatedButton(
                                onPressed: _isProcessing ? null : _processAddOn,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.accent,
                                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                child: _isProcessing
                                    ? const SizedBox(
                                        height: 20,
                                        width: 20,
                                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                      )
                                    : Text(
                                        'Pay ₹${_addOnTotalAmount.toStringAsFixed(0)}',
                                        style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                                      ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
