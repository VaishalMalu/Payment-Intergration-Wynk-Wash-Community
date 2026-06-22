class Vehicle {
  final String id;
  final String userId;
  final String vehicleType; // HATCHBACK | SEDAN | SUV
  final String brandName;
  final String carModel;
  final String license;
  final String status; // ACTIVE | INACTIVE
  final String? color;
  final int? year;
  final String? apartmentId; // renamed from flat_id; FK → apartments.id

  const Vehicle({
    required this.id,
    required this.userId,
    required this.vehicleType,
    required this.brandName,
    required this.carModel,
    required this.license,
    required this.status,
    this.color,
    this.year,
    this.apartmentId,
  });

  factory Vehicle.fromJson(Map<String, dynamic> j) => Vehicle(
        id: j['id'] as String,
        userId: j['user_id'] as String,
        vehicleType: j['vehicle_type'] as String? ?? 'HATCHBACK',
        brandName: j['brand_name'] as String? ?? '',
        carModel: j['car_model'] as String? ?? '',
        license: j['license'] as String,
        status: j['status'] as String? ?? 'ACTIVE',
        color: j['color'] as String?,
        year: j['year'] as int?,
        apartmentId: j['apartment_id'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'user_id': userId,
        'vehicle_type': vehicleType,
        'brand_name': brandName,
        'car_model': carModel,
        'license': license,
        'status': status,
        'color': color,
        'year': year,
        'apartment_id': apartmentId,
      };
}
