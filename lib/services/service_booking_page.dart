import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../core/models/service_model.dart';
import '../core/models/vehicle.dart';
import '../core/services/auth_service.dart';
import '../core/services/vehicle_service.dart';
import '../core/theme/theme.dart';
import 'resident_booking_summary_page.dart';

class ServiceBookingPage extends StatefulWidget {
  final ServiceModel service;
  /// When coming from the Home dashboard, only this vehicle is shown & pre-selected.
  final Vehicle? preselectedVehicle;

  const ServiceBookingPage({
    super.key,
    required this.service,
    this.preselectedVehicle,
  });

  @override
  State<ServiceBookingPage> createState() => _ServiceBookingPageState();
}

class _ServiceBookingPageState extends State<ServiceBookingPage> {
  int _currentStep = 0;

  List<Vehicle> _vehicles = [];
  final List<Vehicle> _selectedVehicles = [];

  DateTime _selectedDate = DateTime.now();
  String? _selectedSlot;

  // Workers assigned to this apartment's zone on the selected date
  // Each entry: { 'worker_id': String, 'start_time': String (HH:mm:ss), 'end_time': String }
  List<Map<String, dynamic>> _assignedWorkers = []; // workers with a shift on selected date
  List<String> _allZoneWorkerIds = []; // all workers belonging to this apartment's zones
  // Bookings on the selected date: { 'worker_id': String, 'slot_start': String, 'slot_end': String? }
  List<Map<String, dynamic>> _dayBookings = [];
  bool _isLoadingSlots = true;

  String? _apartmentId;
  String? _flatNumber;

  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final userId = AuthService().userId!;
      final res = await http.get(
        Uri.parse('${SupabaseConfig.url}/rest/v1/users?id=eq.$userId&select=apartment_id,flat_number'),
        headers: {
          'apikey': SupabaseConfig.anonKey,
          'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
        },
      );
      final list = jsonDecode(res.body) as List;
      if (list.isNotEmpty) {
        _apartmentId = list.first['apartment_id'] as String?;
        _flatNumber = list.first['flat_number'] as String?;
      }

      if (widget.preselectedVehicle != null) {
        // Dashboard tap: only show the selected car, pre-checked
        _vehicles = [widget.preselectedVehicle!];
        _selectedVehicles
          ..clear()
          ..add(widget.preselectedVehicle!);
      } else {
        _vehicles = await VehicleService().getVehiclesForUser(userId);
      }
    } catch (e) {
      // Handle error implicitly
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    await _fetchSlotData();
  }

  Future<void> _fetchSlotData() async {
    if (mounted) setState(() => _isLoadingSlots = true);
    try {
      final dateStr = _selectedDate.toIso8601String().split('T')[0];
      final dateStart = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day, 0, 0, 0).toUtc();
      final dateEnd = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day, 23, 59, 59).toUtc();

      List<Map<String, dynamic>> assignedWorkers = []; // workers with shift on selected date
      List<String> allZoneWorkerIds = []; // all workers belonging to this apartment's zones

      if (_apartmentId != null) {
        // Step 1: Get ALL zones for this apartment
        final zoneList = await Supabase.instance.client
            .from('apartment_zones')
            .select('id')
            .eq('apartment_id', _apartmentId!);

        debugPrint('[Slots] zones found: ${(zoneList as List).length}');

        if ((zoneList as List).isNotEmpty) {
          final zoneIds = zoneList.map((z) => z['id'] as String).toList();

          // Step 2: Get ALL zone worker entries (any date) to know who belongs to this apartment
          final allZoneWorkers = await Supabase.instance.client
              .from('apartment_zone_workers')
              .select('worker_user_id, start_time, end_time, session_date')
              .inFilter('zone_id', zoneIds);

          debugPrint('[Slots] all zoneWorkers (any date): ${(allZoneWorkers as List).length} rows');
          for (final w in allZoneWorkers) {
            debugPrint('[Slots]   row: session_date=${w['session_date']}, start=${w['start_time']}, end=${w['end_time']}, uid=${w['worker_user_id']}');
          }

          // Collect all unique user IDs across all dates
          final allUids = (allZoneWorkers)
              .map((w) => w['worker_user_id'] as String?)
              .whereType<String>()
              .toSet()
              .toList();

          // Filter for selected date
          final zoneWorkersForDate = allZoneWorkers
              .where((w) => w['session_date']?.toString() == dateStr)
              .toList();
          debugPrint('[Slots] zoneWorkers for $dateStr: ${zoneWorkersForDate.length}');

          if (allUids.isNotEmpty) {
            // Resolve all zone worker user IDs -> worker table IDs
            final workerRows = await Supabase.instance.client
                .from('workers')
                .select('id, user_id')
                .inFilter('user_id', allUids);

            debugPrint('[Slots] resolved workerRows: ${(workerRows as List).map((w) => 'uid=${w['user_id']} -> id=${w['id']}').toList()}');

            final uidToId = {
              for (final w in workerRows as List)
                w['user_id'] as String: w['id'] as String,
            };

            // All worker IDs for this apartment (used as fallback when no date assignment)
            allZoneWorkerIds = allUids
                .map((uid) => uidToId[uid])
                .whereType<String>()
                .toList();

            // Workers with a shift on the selected date
            for (final w in zoneWorkersForDate) {
              final uid = w['worker_user_id'] as String?;
              final workerId = uid != null ? uidToId[uid] : null;
              if (workerId != null) {
                assignedWorkers.add({
                  'worker_id': workerId,
                  'start_time': w['start_time'] as String?,
                  'end_time': w['end_time'] as String?,
                });
              }
            }
          }
        }
      }

      // Step 4: Fetch existing bookings on this date for conflict checking
      final residentBookings = await Supabase.instance.client
          .from('resident_booking')
          .select('worker_id, slot_start, slot_end')
          .gte('slot_start', dateStart.toIso8601String())
          .lte('slot_start', dateEnd.toIso8601String())
          .inFilter('status', ['pending', 'confirmed', 'in_progress', 'CONFIRMED', 'PENDING']);

      final userBookings = await Supabase.instance.client
          .from('bookings')
          .select('worker_id, scheduled_at, service_end')
          .gte('scheduled_at', dateStart.toIso8601String())
          .lte('scheduled_at', dateEnd.toIso8601String())
          .inFilter('status', ['ASSIGNED', 'IN_PROGRESS']);

      final allBookings = [
        ...List<Map<String, dynamic>>.from(residentBookings),
        ...(userBookings as List).map((b) => {
          'worker_id': b['worker_id'],
          'slot_start': b['scheduled_at'],
          'slot_end': b['service_end'],
        }),
      ];

      debugPrint('[Slots] assignedWorkers: ${assignedWorkers.length}, allZoneWorkers: ${allZoneWorkerIds.length}, bookings: ${allBookings.length}');

      if (mounted) {
        setState(() {
          _assignedWorkers = assignedWorkers;
          _allZoneWorkerIds = allZoneWorkerIds;
          _dayBookings = allBookings;
          _isLoadingSlots = false;
          if (_selectedSlot != null && !_availableSlots.contains(_selectedSlot)) {
            _selectedSlot = null;
          }
        });
      }
    } catch (e) {
      debugPrint('[Slots] error: $e');
      if (mounted) setState(() => _isLoadingSlots = false);
    }
  }

  List<String> get _availableSlots {
    // Use actual service duration + 15 min buffer for conflict checks
    final serviceDuration = Duration(minutes: widget.service.durationMinutes);
    final slotBlock = Duration(minutes: widget.service.durationMinutes + 15);
    final now = DateTime.now();
    final isToday = _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;

    if (_allZoneWorkerIds.isEmpty) return [];

    // 5:05 PM cutoff — no bookings accepted for today after this time
    if (isToday && (now.hour > 17 || (now.hour == 17 && now.minute >= 5))) return [];

    int toMinutes(String t) {
      final p = t.split(':');
      return int.parse(p[0]) * 60 + int.parse(p[1]);
    }

    final allSlots = <String>[];
    for (int h = 6; h <= 21; h++) {
      for (int m = 0; m < 60; m += 15) {
        if (h == 21 && m > 0) break;
        final period = h < 12 ? 'AM' : 'PM';
        final hour12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
        allSlots.add('${hour12.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')} $period');
      }
    }

    return allSlots.where((label) {
      final parts = label.split(RegExp(r'[: ]'));
      int h = int.parse(parts[0]);
      final m = int.parse(parts[1]);
      if (parts[2] == 'PM' && h != 12) h += 12;
      if (parts[2] == 'AM' && h == 12) h = 0;

      // 45 min buffer from now for today
      if (isToday && h * 60 + m < now.hour * 60 + now.minute + 45) return false;

      final slotStart = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day, h, m);
      final slotEnd = slotStart.add(serviceDuration); // actual service end
      final slotStartMin = h * 60 + m;
      final slotEndMin = slotStartMin + widget.service.durationMinutes;

      // Workers unavailable = on subscription shift OR within 45 min buffer after shift
      int unavailableWorkers = 0;
      for (final worker in _assignedWorkers) {
        final startTime = worker['start_time'] as String?;
        final endTime = worker['end_time'] as String?;
        if (startTime == null || endTime == null) continue;
        final shiftStart = toMinutes(startTime);
        final shiftEnd = toMinutes(endTime);
        final blockedUntil = shiftEnd + 45; // 45 min buffer after subscription work
        if (slotStartMin < blockedUntil && slotEndMin > shiftStart) {
          unavailableWorkers++;
        }
      }

      final freeWorkers = _allZoneWorkerIds.length - unavailableWorkers;
      if (freeWorkers <= 0) return false;

      // Count conflicting addon bookings (using service duration + 15 min buffer)
      int addonBooked = 0;
      for (final b in _dayBookings) {
        if (b['slot_start'] == null) continue;
        final bStart = DateTime.parse(b['slot_start'] as String).toLocal();
        // Use stored slot_end if available, else service duration + 15 min buffer
        final bEnd = b['slot_end'] != null
            ? DateTime.parse(b['slot_end'] as String).toLocal()
            : bStart.add(slotBlock);
        if (bStart.isBefore(slotEnd) && bEnd.isAfter(slotStart)) {
          addonBooked++;
        }
      }

      return addonBooked < freeWorkers;
    }).toList();
  }

  bool _canContinue() {
    switch (_currentStep) {
      case 0:
        return _selectedVehicles.isNotEmpty;
      case 1:
        return _selectedSlot != null;
      case 2:
        return _apartmentId != null;
      default:
        return false;
    }
  }

  void _nextStep() {
    if (_currentStep < 2) {
      setState(() => _currentStep++);
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ResidentBookingSummaryPage(
            service: widget.service,
            selectedVehicles: _selectedVehicles,
            selectedDate: _selectedDate,
            selectedSlot: _selectedSlot!,
            apartmentId: _apartmentId!,
            flatNumber: _flatNumber,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: Text('Book ${widget.service.name}')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _buildStepperHeader(),
                Expanded(child: _buildStepContent()),
                _buildBottomBar(),
              ],
            ),
    );
  }

  Widget _buildStepperHeader() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Row(
        children: [
          _buildStepIndicator(0, Icons.directions_car, "Vehicles"),
          _buildStepLine(0),
          _buildStepIndicator(1, Icons.calendar_month, "Schedule"),
          _buildStepLine(1),
          _buildStepIndicator(2, Icons.location_on, "Address"),
        ],
      ),
    );
  }

  Widget _buildStepIndicator(int step, IconData icon, String label) {
    final isActive = _currentStep == step;
    final isCompleted = _currentStep > step;
    return Column(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: isActive || isCompleted ? AppTheme.accent : Colors.grey[300],
            shape: BoxShape.circle,
          ),
          child: Icon(icon,
              color: isActive || isCompleted ? Colors.white : Colors.grey[600],
              size: 20),
        ),
        const SizedBox(height: 8),
        Text(label,
            style: TextStyle(
                fontSize: 12,
                fontWeight:
                    isActive ? FontWeight.bold : FontWeight.w500,
                color: isActive ? AppTheme.primary : Colors.grey)),
      ],
    );
  }

  Widget _buildStepLine(int step) {
    final isCompleted = _currentStep > step;
    return Expanded(
      child: Container(
        height: 2,
        margin: const EdgeInsets.only(bottom: 24),
        color: isCompleted ? AppTheme.accent : Colors.grey[300],
      ),
    );
  }

  Widget _buildStepContent() {
    switch (_currentStep) {
      case 0:
        return _buildVehiclesStep();
      case 1:
        return _buildScheduleStep();
      case 2:
        return _buildAddressStep();
      default:
        return const SizedBox();
    }
  }

  Widget _buildVehiclesStep() {
    final isLocked = widget.preselectedVehicle != null;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isLocked ? 'Selected Vehicle' : 'Select Vehicles',
            style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppTheme.primary),
          ),
          const SizedBox(height: 8),
          Text(
            isLocked
                ? 'This service will be booked for your selected car.'
                : 'Choose the vehicles you want to book this service for.',
            style: const TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 24),
          if (_vehicles.isEmpty)
            const Text('No vehicles registered.',
                style: TextStyle(color: Colors.grey))
          else
            ..._vehicles.map((v) {
              final isSelected = _selectedVehicles.contains(v);
              return GestureDetector(
                // When locked (pre-selected from Home), tapping does nothing
                onTap: isLocked
                    ? null
                    : () {
                        setState(() {
                          if (isSelected) {
                            _selectedVehicles.remove(v);
                          } else {
                            _selectedVehicles.add(v);
                          }
                        });
                      },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isLocked
                        ? AppTheme.accent.withAlpha(8)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isSelected
                          ? AppTheme.accent
                          : Colors.grey.shade200,
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.directions_car,
                          color: isSelected ? AppTheme.accent : Colors.grey),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${v.brandName} ${v.carModel}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16)),
                            Text(v.license,
                                style: const TextStyle(
                                    color: Colors.grey, fontSize: 13)),
                          ],
                        ),
                      ),
                      if (isSelected)
                        Icon(
                          isLocked
                              ? Icons.lock_outline
                              : Icons.check_circle,
                          color: AppTheme.accent,
                        ),
                    ],
                  ),
                ),
              );
            }),
          if (isLocked) ...[
            const SizedBox(height: 8),
            Row(children: [
              const Icon(Icons.info_outline, size: 13, color: Colors.grey),
              const SizedBox(width: 6),
              Text('To book for a different car, use the Services tab.',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
            ]),
          ],
        ],
      ),
    );
  }

  Widget _buildScheduleStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Select Date',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primary)),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _selectedDate,
                firstDate: DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 30)),
              );
              if (picked != null) {
                setState(() => _selectedDate = picked);
                await _fetchSlotData();
              }
            },
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.calendar_today, color: AppTheme.accent),
                  const SizedBox(width: 12),
                  Text(
                      DateFormat('dd MMM yyyy').format(_selectedDate),
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 15)),
                  const Spacer(),
                  const Icon(Icons.chevron_right, color: Colors.grey),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text('Time',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primary)),
          const SizedBox(height: 12),
          _buildSlotsSection(),
        ],
      ),
    );
  }

  Widget _buildSlotsSection() {
    if (_isLoadingSlots) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final now = DateTime.now();
    final isToday = _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;

    // 5:05 PM cutoff — no more bookings for today
    if (isToday && (now.hour > 17 || (now.hour == 17 && now.minute >= 5))) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.orange.shade50,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.orange.shade200),
        ),
        child: Column(
          children: [
            const Icon(Icons.access_time_filled, color: Colors.orange, size: 40),
            const SizedBox(height: 12),
            const Text('Bookings Closed for Today',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.primary)),
            const SizedBox(height: 8),
            Text('We accept bookings until 5:05 PM. Please select a future date.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.grey[600])),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () async {
                final tomorrow = DateTime.now().add(const Duration(days: 1));
                setState(() {
                  _selectedDate = tomorrow;
                  _selectedSlot = null;
                });
                await _fetchSlotData();
              },
              icon: const Icon(Icons.arrow_forward),
              label: const Text('Book for Tomorrow'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.accent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      );
    }

    final slots = _availableSlots;

    if (slots.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text(
            'No slots available for this date. Please try another day.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: Colors.grey[600]),
          ),
        ),
      );
    }

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: slots.map((display) {
        final isSelected = _selectedSlot == display;
        return GestureDetector(
          onTap: () => setState(() => _selectedSlot = display),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isSelected ? AppTheme.accent : Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isSelected ? AppTheme.accent : Colors.grey.shade300,
                width: 1.5,
              ),
              boxShadow: [
                if (isSelected)
                  BoxShadow(
                    color: AppTheme.accent.withValues(alpha: 0.2),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
              ],
            ),
            child: Text(
              display,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isSelected ? Colors.white : AppTheme.primary,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildAddressStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Confirm Address',
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primary)),
          const SizedBox(height: 8),
          const Text(
              'The service will be provided at your registered apartment address.',
              style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 24),
          if (_apartmentId == null)
            const Text(
                'No apartment address found. Please update your profile.',
                style: TextStyle(color: Colors.red))
          else
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.location_on,
                      color: AppTheme.accent, size: 32),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Your Apartment',
                            style: TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 16)),
                        const SizedBox(height: 4),
                        Text(
                            _flatNumber != null
                                ? 'Flat $_flatNumber'
                                : 'Registered Address',
                            style: const TextStyle(
                                color: Colors.grey, fontSize: 14)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, -5))
        ],
      ),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: _canContinue() ? _nextStep : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.accent,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
          ),
          child: Text(
              _currentStep == 2 ? 'Review Summary' : 'Continue',
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white)),
        ),
      ),
    );
  }
}
