import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../config/supabase_config.dart';
import '../../config/support_config.dart';
import '../../core/services/auth_service.dart';

class SupportContact {
  final String role;
  final String name;
  final String? phone;
  final String? email;

  const SupportContact({
    required this.role,
    required this.name,
    this.phone,
    this.email,
  });
}

class SupportMessage {
  final String id;
  final String senderType;
  final String message;
  final DateTime createdAt;

  const SupportMessage({
    required this.id,
    required this.senderType,
    required this.message,
    required this.createdAt,
  });

  factory SupportMessage.fromJson(Map<String, dynamic> json) => SupportMessage(
        id: json['id'] as String,
        senderType: json['sender_type'] as String? ?? 'resident',
        message: json['message'] as String,
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
            DateTime.now(),
      );

  bool get isResident => senderType == 'resident';
}

class SupportService {
  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'apikey': SupabaseConfig.anonKey,
        'Authorization':
            'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
      };

  Future<List<SupportContact>> loadContacts() async {
    final contacts = <SupportContact>[
      const SupportContact(
        role: 'WynkWash',
        name: SupportConfig.wynkName,
        phone: SupportConfig.wynkPhone,
        email: SupportConfig.wynkEmail,
      ),
    ];

    final userId = AuthService().userId;
    if (userId == null) return contacts;

    try {
      final userRes = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/users?id=eq.$userId&select=apartment_id,name,phone,email&limit=1'),
        headers: _headers,
      );
      if (userRes.statusCode != 200) return contacts;

      final users = jsonDecode(userRes.body) as List;
      if (users.isEmpty) return contacts;
      final user = users.first as Map<String, dynamic>;
      final aptId = user['apartment_id'] as String?;

      if (user['phone'] != null) {
        contacts.add(SupportContact(
          role: 'You',
          name: user['name'] as String? ?? 'Resident',
          phone: user['phone'] as String?,
          email: user['email'] as String?,
        ));
      }

      if (aptId == null) return contacts;

      final secRes = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/apartment_view_logins?apartment_id=eq.$aptId&select=contact_name,contact_phone&limit=1'),
        headers: _headers,
      );
      if (secRes.statusCode == 200) {
        final secList = jsonDecode(secRes.body) as List;
        if (secList.isNotEmpty) {
          final sec = secList.first as Map<String, dynamic>;
          contacts.insert(
            1,
            SupportContact(
              role: 'Secretary',
              name: sec['contact_name'] as String? ??
                  SupportConfig.secretaryFallbackName,
              phone: sec['contact_phone'] as String?,
            ),
          );
        }
      }
    } catch (_) {}

    return contacts;
  }

  Future<List<SupportMessage>> fetchMessages({int limit = 50}) async {
    final userId = AuthService().userId;
    if (userId == null) return [];

    try {
      final res = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/support_chat_messages?user_id=eq.$userId&order=created_at.asc&limit=$limit'),
        headers: _headers,
      );
      if (res.statusCode != 200) return [];
      final list = jsonDecode(res.body) as List;
      return list
          .map((e) => SupportMessage.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<SupportMessage?> sendMessage(String text) async {
    final userId = AuthService().userId;
    if (userId == null || text.trim().isEmpty) return null;

    String? apartmentId;
    try {
      final userRes = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/users?id=eq.$userId&select=apartment_id&limit=1'),
        headers: _headers,
      );
      if (userRes.statusCode == 200) {
        final list = jsonDecode(userRes.body) as List;
        if (list.isNotEmpty) {
          apartmentId = (list.first as Map<String, dynamic>)['apartment_id']
              as String?;
        }
      }
    } catch (_) {}

    try {
      final res = await http.post(
        Uri.parse('${SupabaseConfig.url}/rest/v1/support_chat_messages'),
        headers: {..._headers, 'Prefer': 'return=representation'},
        body: jsonEncode({
          'user_id': userId,
          if (apartmentId != null) 'apartment_id': apartmentId,
          'sender_type': 'resident',
          'message': text.trim(),
        }),
      );
      if (res.statusCode != 200 && res.statusCode != 201) return null;
      final list = jsonDecode(res.body) as List;
      if (list.isEmpty) return null;
      return SupportMessage.fromJson(list.first as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }
}
