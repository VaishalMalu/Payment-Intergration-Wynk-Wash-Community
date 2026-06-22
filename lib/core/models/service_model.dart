class ServiceModel {
  final String id;
  final String name;
  final String category;
  final String description;
  final double basePrice;
  final double mrp;
  final double saveAmount;
  final int durationMinutes;
  final bool isActive;
  final List<String> innerDescription;
  final String serviceFor;

  const ServiceModel({
    required this.id,
    required this.name,
    required this.category,
    required this.description,
    required this.basePrice,
    required this.mrp,
    required this.saveAmount,
    required this.durationMinutes,
    required this.isActive,
    required this.innerDescription,
    required this.serviceFor,
  });

  factory ServiceModel.fromJson(Map<String, dynamic> j) {
    final raw = j['inner_description'];
    List<String> desc = [];
    if (raw is List) {
      desc = raw.map((e) => e.toString()).toList();
    }
    final basePrice = double.parse((j['base_price'] ?? 0).toString());
    final saveAmount = double.parse((j['save_amount'] ?? 0).toString());
    // mrp = base_price + save_amount (worker app doesn't store mrp separately)
    final mrp = j['mrp'] != null
        ? double.parse(j['mrp'].toString())
        : basePrice + saveAmount;
    return ServiceModel(
      id: j['id'] as String,
      name: j['name'] as String,
      category: j['category'] as String? ?? 'General',
      description: j['description'] as String? ?? '',
      basePrice: basePrice,
      mrp: mrp,
      saveAmount: saveAmount,
      durationMinutes: j['duration_minutes'] as int? ?? 60,
      isActive: j['is_active'] as bool? ?? true,
      innerDescription: desc,
      serviceFor: j['service_for'] as String? ?? 'INDIVIDUAL',
    );
  }
}
