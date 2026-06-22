import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../config/supabase_config.dart';
import '../models/service_model.dart';
import 'auth_service.dart';

class ServiceCatalogService {
  static final ServiceCatalogService _i = ServiceCatalogService._();
  factory ServiceCatalogService() => _i;
  ServiceCatalogService._();

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'apikey': SupabaseConfig.anonKey,
        'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
      };

  Future<List<ServiceModel>> getActiveServices() async {
    try {
      final res = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/services'
            '?is_active=eq.true'
            '&select=id,name,category,description,inner_description,base_price,save_amount,duration_minutes,service_for,is_active'
            '&order=created_at.asc'),
        headers: _headers,
      );
      if (res.statusCode != 200) return [];
      final list = jsonDecode(res.body) as List;
      return list.map((e) => ServiceModel.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<ServiceModel?> getServiceById(String id) async {
    final res = await http.get(
      Uri.parse('${SupabaseConfig.url}/rest/v1/services?id=eq.$id'),
      headers: _headers,
    );
    if (res.statusCode != 200) return null;
    final list = jsonDecode(res.body) as List;
    if (list.isEmpty) return null;
    return ServiceModel.fromJson(list.first as Map<String, dynamic>);
  }
}
