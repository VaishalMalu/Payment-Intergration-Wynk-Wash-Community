import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../config/supabase_config.dart';
import '../models/vehicle.dart';
import 'auth_service.dart';

class VehicleService {
  static final VehicleService _i = VehicleService._();
  factory VehicleService() => _i;
  VehicleService._();

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'apikey': SupabaseConfig.anonKey,
        'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
      };

  Future<List<Vehicle>> getVehiclesForApartment(String apartmentId) async {
    final res = await http.get(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/vehicles?apartment_id=eq.$apartmentId&status=eq.ACTIVE&order=created_at'),
      headers: _headers,
    );
    if (res.statusCode != 200) throw Exception('Failed to load vehicles');
    final list = jsonDecode(res.body) as List;
    return list.map((e) => Vehicle.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<Vehicle>> getVehiclesForUser(String userId) async {
    final res = await http.get(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/vehicles?user_id=eq.$userId&status=eq.ACTIVE&order=created_at'),
      headers: _headers,
    );
    if (res.statusCode != 200) throw Exception('Failed to load vehicles');
    final list = jsonDecode(res.body) as List;
    return list.map((e) => Vehicle.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> deleteVehicle(String vehicleId) async {
    // Soft delete — set status to INACTIVE to preserve history
    final res = await http.patch(
      Uri.parse('${SupabaseConfig.url}/rest/v1/vehicles?id=eq.$vehicleId'),
      headers: {..._headers, 'Prefer': 'return=minimal'},
      body: jsonEncode({'status': 'INACTIVE'}),
    );
    if (res.statusCode != 200 && res.statusCode != 204) {
      throw Exception('Failed to delete vehicle (${res.statusCode})');
    }
  }

  Future<Vehicle> addVehicle({
    required String apartmentId,
    required String userId,
    required String license,
    required String vehicleType,
    required String brandName,
    String carModel = '',
    String? color,
    int? year,
  }) async {
    final trimmed = license.trim();
    if (trimmed.isEmpty) throw Exception('License plate cannot be empty');

    final body = jsonEncode({
      'user_id': userId,
      'apartment_id': apartmentId,
      'license': trimmed.toUpperCase(),
      'vehicle_type': vehicleType,
      'brand_name': brandName,
      'car_model': carModel.isEmpty ? brandName : carModel, // fallback to brand if empty
      'status': 'ACTIVE',
      if (color != null) 'color': color,
      if (year != null) 'year': year,
    });

    final res = await http.post(
      Uri.parse('${SupabaseConfig.url}/rest/v1/vehicles'),
      headers: {..._headers, 'Prefer': 'return=representation'},
      body: body,
    );

    if (res.statusCode == 409) throw Exception('This vehicle is already registered');
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception('Failed to add vehicle (${res.statusCode})');
    }

    final data = jsonDecode(res.body);
    final map = data is List ? data.first : data;
    return Vehicle.fromJson(map as Map<String, dynamic>);
  }
}
