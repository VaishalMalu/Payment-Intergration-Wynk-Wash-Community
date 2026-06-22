import 'package:flutter/material.dart';
import '../core/models/service_model.dart';
import '../core/models/vehicle.dart';
import '../core/theme/theme.dart';
import 'service_booking_page.dart';

class ServiceDetailPage extends StatelessWidget {
  final ServiceModel service;
  final Vehicle? preselectedVehicle;

  const ServiceDetailPage({
    super.key,
    required this.service,
    this.preselectedVehicle,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: Text(service.name)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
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
                  const Icon(Icons.car_repair, color: Colors.white, size: 48),
                  const SizedBox(height: 12),
                  Text(service.name,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 20),
                      textAlign: TextAlign.center),
                  const SizedBox(height: 4),
                  Text(service.category,
                      style: const TextStyle(color: Colors.white60, fontSize: 13)),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('₹${service.basePrice.toStringAsFixed(0)}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 28)),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('₹${service.mrp.toStringAsFixed(0)}',
                              style: const TextStyle(
                                  decoration: TextDecoration.lineThrough,
                                  color: Colors.white54, fontSize: 14)),
                          Text('Save ₹${service.saveAmount.toStringAsFixed(0)}',
                              style: TextStyle(color: Colors.green.shade300, fontSize: 12, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Duration
            Row(
              children: [
                const Icon(Icons.timer_outlined, size: 16, color: Colors.grey),
                const SizedBox(width: 6),
                Text('${service.durationMinutes}–${service.durationMinutes + 30} mins',
                    style: const TextStyle(color: Colors.grey, fontSize: 13)),
              ],
            ),
            const SizedBox(height: 20),

            // What's included
            const Text("What's Included",
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppTheme.primary)),
            const SizedBox(height: 12),
            ...service.innerDescription.map((item) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle, color: Colors.green, size: 18),
                      const SizedBox(width: 10),
                      Expanded(child: Text(item, style: const TextStyle(fontSize: 14))),
                    ],
                  ),
                )),
            const SizedBox(height: 32),

            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ServiceBookingPage(
                      service: service,
                      preselectedVehicle: preselectedVehicle,
                    ),
                  ),
                ),
                child: Text('Book Now — ₹${service.basePrice.toStringAsFixed(0)}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
