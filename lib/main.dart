import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config/supabase_config.dart';
import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: SupabaseConfig.url,
    anonKey: SupabaseConfig.anonKey,
  );

  // Firebase / FCM is optional — only initialize if google-services.json is present.
  // To enable: add google-services.json to android/app/ and GoogleService-Info.plist to ios/Runner/
  // then uncomment the lines below and add firebase_core + firebase_messaging to pubspec.yaml
  //
  // import 'package:firebase_core/firebase_core.dart';
  // import 'core/services/notification_service.dart';
  // await Firebase.initializeApp();
  // await NotificationService().initialize();

  runApp(const WynkCommunityApp());
}
