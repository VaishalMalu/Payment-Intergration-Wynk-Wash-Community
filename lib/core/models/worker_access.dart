class WorkerAccess {
  final String id;
  final String apartmentId;
  final String workerId;
  final String workerName;
  final String? serviceRequestId;
  final DateTime accessStart;
  final DateTime accessEnd;
  final String status; // active | expired | removed

  const WorkerAccess({
    required this.id,
    required this.apartmentId,
    required this.workerId,
    required this.workerName,
    this.serviceRequestId,
    required this.accessStart,
    required this.accessEnd,
    required this.status,
  });

  bool get isCurrentlyActive {
    final now = DateTime.now();
    return status == 'active' &&
        now.isAfter(accessStart) &&
        now.isBefore(accessEnd);
  }

  factory WorkerAccess.fromJson(Map<String, dynamic> j) {
    // access_start/access_end added by migration 006; fallback to allowed_from/allowed_until
    final startRaw = j['access_start'] as String? ?? j['allowed_from'] as String?;
    final endRaw = j['access_end'] as String? ?? j['allowed_until'] as String?;
    final now = DateTime.now();

    return WorkerAccess(
      id: j['id'] as String,
      apartmentId: j['apartment_id'] as String,
      workerId: j['worker_id'] as String,
      workerName: j['worker_name'] as String? ?? 'Worker',
      serviceRequestId: j['service_request_id'] as String?,
      accessStart: startRaw != null ? DateTime.parse(startRaw) : now,
      accessEnd: endRaw != null ? DateTime.parse(endRaw) : now.add(const Duration(hours: 2)),
      status: j['status'] as String? ??
          ((j['is_active'] as bool? ?? false) ? 'active' : 'removed'),
    );
  }
}

class ApartmentWorker {
  final String id;
  final String apartmentId;
  final String workerId;
  final String workerName;
  final String workerPhone;
  final String accessType;
  final bool isActive;
  final bool isCoordinator;
  final String? photoUrl;

  const ApartmentWorker({
    required this.id,
    required this.apartmentId,
    required this.workerId,
    required this.workerName,
    required this.workerPhone,
    required this.accessType,
    required this.isActive,
    this.isCoordinator = false,
    this.photoUrl,
  });

  factory ApartmentWorker.fromJson(Map<String, dynamic> j) => ApartmentWorker(
        id: j['id'] as String,
        apartmentId: j['apartment_id'] as String,
        workerId: j['worker_id'] as String,
        workerName: j['worker_name'] as String? ?? 'Worker ${(j['worker_id'] as String).substring(0, 6)}',
        workerPhone: j['worker_phone'] as String? ?? '-',
        accessType: j['access_type'] as String? ?? 'permanent',
        isActive: j['is_active'] as bool? ?? true,
        isCoordinator: j['is_coordinator'] as bool? ?? false,
        photoUrl: j['profile_photo_url'] as String?,
      );
}
