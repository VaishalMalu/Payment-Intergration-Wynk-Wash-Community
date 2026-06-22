import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../core/models/service_model.dart';
import '../core/models/vehicle.dart';
import '../core/theme/theme.dart';

class BookingConfirmationPage extends StatelessWidget {
  final String bookingId;
  final ServiceModel service;
  final List<Vehicle> selectedVehicles;
  final DateTime selectedDate;
  final String selectedSlot;
  final String? flatNumber;
  final double totalAmount;
  final String paymentId;

  const BookingConfirmationPage({
    super.key,
    required this.bookingId,
    required this.service,
    required this.selectedVehicles,
    required this.selectedDate,
    required this.selectedSlot,
    this.flatNumber,
    required this.totalAmount,
    required this.paymentId,
  });

  // Short reference from booking UUID
  String get _refNumber => bookingId.split('-').first.toUpperCase();

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppTheme.surface,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const SizedBox(height: 24),
                // Success icon
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check_circle_rounded,
                      color: Colors.green, size: 56),
                ),
                const SizedBox(height: 20),
                const Text('Booking Confirmed!',
                    style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary)),
                const SizedBox(height: 6),
                const Text("We'll assign a worker shortly.",
                    style: TextStyle(color: Colors.grey, fontSize: 14)),
                const SizedBox(height: 28),

                // Reference number
                GestureDetector(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: _refNumber));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Reference number copied')),
                    );
                  },
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
                    decoration: BoxDecoration(
                      color: AppTheme.accent.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: AppTheme.accent.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Column(children: [
                          const Text('Booking Reference',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                  fontWeight: FontWeight.w600)),
                          const SizedBox(height: 4),
                          Text(_refNumber,
                              style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 3,
                                  color: AppTheme.primary)),
                        ]),
                        const SizedBox(width: 10),
                        const Icon(Icons.copy, size: 16, color: Colors.grey),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Booking details card
                _Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Booking Details',
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primary)),
                      const SizedBox(height: 16),
                      _Row(Icons.car_repair_outlined, 'Service', service.name),
                      const SizedBox(height: 12),
                      _Row(Icons.directions_car_outlined, 'Vehicles',
                          selectedVehicles
                              .map((v) => '${v.brandName} ${v.carModel}')
                              .join(', ')),
                      const SizedBox(height: 12),
                      _Row(Icons.calendar_today_outlined, 'Date',
                          DateFormat('dd MMM yyyy').format(selectedDate)),
                      const SizedBox(height: 12),
                      _Row(Icons.schedule_outlined, 'Time', selectedSlot),
                      if (flatNumber != null) ...[
                        const SizedBox(height: 12),
                        _Row(Icons.location_on_outlined, 'Location',
                            'Flat $flatNumber'),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Payment card
                _Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Payment',
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primary)),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Amount Paid',
                              style:
                                  TextStyle(color: Colors.grey, fontSize: 13)),
                          Text('₹${totalAmount.toStringAsFixed(0)}',
                              style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.green)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Payment ID',
                              style:
                                  TextStyle(color: Colors.grey, fontSize: 13)),
                          Text(
                            paymentId.length > 16
                                ? '${paymentId.substring(0, 16)}...'
                                : paymentId,
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.primary),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),

                // Go home button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context)
                        .pushNamedAndRemoveUntil('/home', (_) => false),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.accent,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('Back to Home',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4)),
        ],
      ),
      child: child,
    );
  }
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _Row(this.icon, this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 18, color: AppTheme.accent),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: const TextStyle(fontSize: 11, color: Colors.grey)),
          const SizedBox(height: 2),
          Text(value,
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primary)),
        ]),
      ),
    ]);
  }
}
