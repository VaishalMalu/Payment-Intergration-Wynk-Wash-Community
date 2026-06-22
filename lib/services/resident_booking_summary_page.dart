import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/models/service_model.dart';
import '../core/models/vehicle.dart';
import '../core/services/auth_service.dart';
import '../core/services/payment_service.dart';
import '../core/theme/theme.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../config/supabase_config.dart';
import 'booking_confirmation_page.dart';

class ResidentBookingSummaryPage extends StatefulWidget {
  final ServiceModel service;
  final List<Vehicle> selectedVehicles;
  final DateTime selectedDate;
  final String selectedSlot;
  final String apartmentId;
  final String? flatNumber;

  const ResidentBookingSummaryPage({
    super.key,
    required this.service,
    required this.selectedVehicles,
    required this.selectedDate,
    required this.selectedSlot,
    required this.apartmentId,
    this.flatNumber,
  });

  @override
  State<ResidentBookingSummaryPage> createState() => _ResidentBookingSummaryPageState();
}

class _ResidentBookingSummaryPageState extends State<ResidentBookingSummaryPage> {
  bool _isProcessing = false;

  double get _baseAmount => widget.service.basePrice * widget.selectedVehicles.length;
  double get _tax => _baseAmount * 0.18; // Example tax 18%
  double get _totalAmount => _baseAmount + _tax;

  Future<void> _confirmAndPay() async {
    setState(() => _isProcessing = true);
    
    final amountInPaise = (_totalAmount * 100).round();

    await PaymentService().initiatePayment(
      amountInPaise: amountInPaise,
      description: 'Booking for ${widget.service.name}',
      onSuccess: (paymentId, _) async {
        try {
          final bookingId = await _createResidentBooking(paymentId);
          if (mounted) {
            setState(() => _isProcessing = false);
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(
                builder: (_) => BookingConfirmationPage(
                  bookingId: bookingId,
                  service: widget.service,
                  selectedVehicles: widget.selectedVehicles,
                  selectedDate: widget.selectedDate,
                  selectedSlot: widget.selectedSlot,
                  flatNumber: widget.flatNumber,
                  totalAmount: _totalAmount,
                  paymentId: paymentId,
                ),
              ),
            );
          }
        } catch (e) {
          if (mounted) {
            setState(() => _isProcessing = false);
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error saving booking: $e'), backgroundColor: Colors.red));
          }
        }
      },
      onFailure: (error) {
        if (mounted) {
          setState(() => _isProcessing = false);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Payment failed: $error'), backgroundColor: Colors.red));
        }
      },
    );
  }

  Future<String> _createResidentBooking(String paymentId) async {
    final userId = AuthService().userId;
    if (userId == null) throw Exception('User not logged in');

    final vehiclesPayload = widget.selectedVehicles.map((v) => {
      'vehicle_id': v.id,
      'service_ids': [widget.service.id]
    }).toList();

    // Parse slot time including minutes (e.g. "06:15 PM")
    final timeParts = widget.selectedSlot.split(' ')[0].split(':');
    var hour = int.tryParse(timeParts[0]) ?? 9;
    final minute = int.tryParse(timeParts.length > 1 ? timeParts[1] : '0') ?? 0;
    if (widget.selectedSlot.contains('PM') && hour != 12) hour += 12;
    if (widget.selectedSlot.contains('AM') && hour == 12) hour = 0;

    final slotStart = DateTime(widget.selectedDate.year, widget.selectedDate.month, widget.selectedDate.day, hour, minute);
    final slotEnd = slotStart.add(Duration(minutes: widget.service.durationMinutes + 15)); // service time + 15 min buffer
    final dateStr = widget.selectedDate.toIso8601String().split('T')[0];

    final headers = {
      'apikey': SupabaseConfig.anonKey,
      'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
    };

    // Auto-assign: find first approved worker free at this slot
    String? assignedWorkerId;
    try {
      final workersRes = await http.get(
        Uri.parse('${SupabaseConfig.url}/rest/v1/workers?status=eq.APPROVED&select=id'),
        headers: headers,
      );
      if (workersRes.statusCode == 200) {
        final workers = jsonDecode(workersRes.body) as List;
        for (final w in workers) {
          final wId = w['id'] as String;

          // Check resident_booking conflicts for this worker
          final rbRes = await http.get(
            Uri.parse(
              '${SupabaseConfig.url}/rest/v1/resident_booking'
              '?worker_id=eq.$wId'
              '&slot_start=gte.${dateStr}T00:00:00'
              '&slot_start=lte.${dateStr}T23:59:59'
              '&status=in.(confirmed,ASSIGNED,IN_PROGRESS)'
              '&select=slot_start,slot_end',
            ),
            headers: headers,
          );

          // Check bookings (user app) conflicts for this worker
          final bRes = await http.get(
            Uri.parse(
              '${SupabaseConfig.url}/rest/v1/bookings'
              '?worker_id=eq.$wId'
              '&scheduled_at=gte.${dateStr}T00:00:00'
              '&scheduled_at=lte.${dateStr}T23:59:59'
              '&status=in.(SCHEDULED,ASSIGNED,IN_PROGRESS)'
              '&select=scheduled_at,service_end',
            ),
            headers: headers,
          );

          bool free = true;

          // Check against resident_booking
          if (rbRes.statusCode == 200) {
            for (final b in jsonDecode(rbRes.body) as List) {
              if (b['slot_start'] == null) continue;
              final bStart = DateTime.parse(b['slot_start'] as String).toLocal();
              final bEnd = b['slot_end'] != null
                  ? DateTime.parse(b['slot_end'] as String).toLocal()
                  : bStart.add(const Duration(minutes: 45));
              if (bStart.isBefore(slotEnd) && bEnd.isAfter(slotStart)) {
                free = false;
                break;
              }
            }
          }

          // Check against bookings (user app)
          if (free && bRes.statusCode == 200) {
            for (final b in jsonDecode(bRes.body) as List) {
              if (b['scheduled_at'] == null) continue;
              final bStart = DateTime.parse(b['scheduled_at'] as String).toLocal();
              final bEnd = b['service_end'] != null
                  ? DateTime.parse(b['service_end'] as String).toLocal()
                  : bStart.add(const Duration(minutes: 45));
              if (bStart.isBefore(slotEnd) && bEnd.isAfter(slotStart)) {
                free = false;
                break;
              }
            }
          }

          if (free) {
            assignedWorkerId = wId;
            break;
          }
        }
      }
    } catch (_) {}

    if (assignedWorkerId == null) {
      throw Exception('No available worker for the selected slot. Please choose a different time.');
    }

    final res = await http.post(
      Uri.parse('${SupabaseConfig.url}/rest/v1/resident_booking'),
      headers: {
        'Content-Type': 'application/json',
        'apikey': SupabaseConfig.anonKey,
        'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
        'Prefer': 'return=representation',
      },
      body: jsonEncode({
        'user_id': userId,
        'apartment_id': widget.apartmentId,
        'vehicles': vehiclesPayload,
        'slot_start': slotStart.toUtc().toIso8601String(),
        'slot_end': slotEnd.toUtc().toIso8601String(),
        'total_amount': _totalAmount,
        'payment_id': paymentId,
        'status': 'confirmed',
        'worker_id': assignedWorkerId,
      }),
    );

    if (res.statusCode != 201) {
      throw Exception('Failed to create booking: ${res.body}');
    }

    final created = jsonDecode(res.body) as List;
    return created.isNotEmpty ? (created.first['id'] as String) : 'unknown';
  }



  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Booking Summary')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSummaryCard(),
            const SizedBox(height: 20),
            _buildPaymentCard(),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, -5))],
        ),
        child: ElevatedButton(
          onPressed: _isProcessing ? null : _confirmAndPay,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.accent,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: _isProcessing
              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : Text('Pay ₹${_totalAmount.toStringAsFixed(0)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
        ),
      ),
    );
  }

  Widget _buildSummaryCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 5))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Booking Details', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.primary)),
          const SizedBox(height: 16),
          _detailRow(Icons.car_repair, 'Service', widget.service.name),
          const SizedBox(height: 12),
          _detailRow(Icons.directions_car, 'Vehicles', widget.selectedVehicles.map((v) => '${v.brandName} ${v.carModel}').join(', ')),
          const SizedBox(height: 12),
          _detailRow(Icons.event, 'Date', DateFormat('dd MMM yyyy').format(widget.selectedDate)),
          const SizedBox(height: 12),
          _detailRow(Icons.schedule, 'Time', widget.selectedSlot),
          const SizedBox(height: 12),
          _detailRow(Icons.location_on, 'Location', widget.flatNumber != null ? 'Flat ${widget.flatNumber}' : 'Your Apartment'),
        ],
      ),
    );
  }

  Widget _buildPaymentCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 5))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Payment Summary', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.primary)),
          const SizedBox(height: 16),
          _priceRow('${widget.service.name} (x${widget.selectedVehicles.length})', _baseAmount),
          const SizedBox(height: 8),
          _priceRow('Taxes (18%)', _tax),
          const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider()),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Total Amount', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primary)),
              Text('₹${_totalAmount.toStringAsFixed(0)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppTheme.accent)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: AppTheme.accent),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 2),
            Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.primary)),
          ],
        ),
      ],
    );
  }

  Widget _priceRow(String label, double amount) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 14, color: Colors.grey)),
        Text('₹${amount.toStringAsFixed(0)}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.primary)),
      ],
    );
  }
}
