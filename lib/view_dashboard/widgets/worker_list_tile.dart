import 'package:flutter/material.dart';
import '../../core/models/worker_access.dart';
import '../../core/theme/theme.dart';

class WorkerListTile extends StatelessWidget {
  final ApartmentWorker worker;
  const WorkerListTile({super.key, required this.worker});

  @override
  Widget build(BuildContext context) {
    final isCoord = worker.isCoordinator;
    final isActive = worker.isActive;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: !isActive ? Colors.red.shade100 : Colors.grey.shade200),
      ),
      child: Row(children: [
        CircleAvatar(
          radius: 22,
          backgroundColor: isCoord
              ? Colors.blue.withAlpha(30)
              : AppTheme.accent.withAlpha(30),
          child: worker.photoUrl != null && worker.photoUrl!.isNotEmpty
              ? ClipOval(
                  child: Image.network(
                    worker.photoUrl!,
                    width: 44, height: 44, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Icon(
                      isCoord ? Icons.manage_accounts : Icons.engineering,
                      color: isCoord ? Colors.blue : AppTheme.accent,
                      size: 20,
                    ),
                  ),
                )
              : Icon(
                  isCoord ? Icons.manage_accounts : Icons.engineering,
                  color: isCoord ? Colors.blue : AppTheme.accent,
                  size: 20,
                ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(worker.workerName,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, color: AppTheme.primary)),
            Text(worker.workerPhone,
                style: const TextStyle(color: Colors.grey, fontSize: 12)),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          // Role badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: isCoord
                  ? Colors.blue.withAlpha(20)
                  : AppTheme.accent.withAlpha(20),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              isCoord ? 'Coordinator' : 'Worker',
              style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: isCoord ? Colors.blue.shade700 : AppTheme.accent),
            ),
          ),
          const SizedBox(height: 4),
          // Active / suspended badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: isActive
                  ? Colors.green.withAlpha(20)
                  : Colors.red.withAlpha(20),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              isActive ? 'Active' : 'Inactive',
              style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: isActive ? Colors.green.shade700 : Colors.red),
            ),
          ),
        ]),
      ]),
    );
  }
}

class AccessLogTile extends StatelessWidget {
  final WorkerAccess access;
  const AccessLogTile({super.key, required this.access});

  @override
  Widget build(BuildContext context) {
    final active = access.isCurrentlyActive;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: active ? Colors.green.shade50 : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: active ? Colors.green.shade200 : Colors.grey.shade200),
      ),
      child: Row(children: [
        Icon(active ? Icons.check_circle : Icons.access_time,
            color: active ? Colors.green : Colors.grey, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(access.workerName,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, color: AppTheme.primary)),
            Text(
              '${_fmt(access.accessStart)} – ${_fmt(access.accessEnd)}',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: active ? Colors.green.shade100 : Colors.grey.shade100,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(active ? 'ALLOWED' : access.status.toUpperCase(),
              style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: active ? Colors.green.shade700 : Colors.grey)),
        ),
      ]),
    );
  }

  String _fmt(DateTime dt) =>
      '${dt.day}/${dt.month} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
}
