import 'package:flutter/material.dart';
import '../core/models/service_model.dart';
import '../core/models/subscription.dart';
import '../core/models/vehicle.dart';
import '../core/services/auth_service.dart';
import '../core/services/service_catalog_service.dart';
import '../core/services/subscription_service.dart';
import '../core/theme/theme.dart';
import 'service_detail_page.dart';

class ServiceListPage extends StatefulWidget {
  /// When provided (navigated from Home), the booking is pre-scoped to this vehicle.
  final Vehicle? preselectedVehicle;

  const ServiceListPage({super.key, this.preselectedVehicle});

  @override
  State<ServiceListPage> createState() => _ServiceListPageState();
}

class _ServiceListPageState extends State<ServiceListPage> {
  List<ServiceModel> _services = [];
  bool _loading = true;
  Subscription? _sub;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final services = await ServiceCatalogService().getActiveServices();
      final sub = await SubscriptionService().getActiveSubscription(AuthService().userId ?? '');
      if (mounted) {
        setState(() {
          _services = services;
          _sub = sub;
          _loading = false;
        });
      }
    } catch (_) {
      // services table may not exist yet — show empty state
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Add-On Services')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _services.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (_, i) => _ServiceCard(
                      service: _services[i],
                      preselectedVehicle: widget.preselectedVehicle,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ServiceDetailPage(
                            service: _services[i],
                            preselectedVehicle: widget.preselectedVehicle,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  final ServiceModel service;
  final Vehicle? preselectedVehicle;
  final VoidCallback onTap;

  const _ServiceCard({
    required this.service,
    required this.onTap,
    this.preselectedVehicle,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppTheme.accent.withAlpha(20),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.car_repair, color: AppTheme.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(service.name,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: AppTheme.primary)),
                  Text(service.description,
                      style: const TextStyle(color: Colors.grey, fontSize: 12)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text('₹${service.basePrice.toStringAsFixed(0)}',
                          style: const TextStyle(fontWeight: FontWeight.w800, color: AppTheme.accent, fontSize: 16)),
                      const SizedBox(width: 8),
                      Text('₹${service.mrp.toStringAsFixed(0)}',
                          style: const TextStyle(
                              decoration: TextDecoration.lineThrough,
                              color: Colors.grey, fontSize: 13)),
                      const SizedBox(width: 8),
                      Text('Save ₹${service.saveAmount.toStringAsFixed(0)}',
                          style: TextStyle(color: Colors.green.shade600, fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.grey),
          ],
        ),
      ),
    );
  }
}
