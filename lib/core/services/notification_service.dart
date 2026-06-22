import 'package:flutter/material.dart';

/// Notification service — Firebase/FCM disabled until google-services.json is added.
/// To enable: add google-services.json to android/app/, uncomment firebase deps in pubspec.yaml,
/// and restore the full implementation.
class NotificationService {
  static final NotificationService _i = NotificationService._();
  factory NotificationService() => _i;
  NotificationService._();

  // Placeholder navigator key — used when Firebase is enabled
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  Future<void> initialize() async {
    // No-op until Firebase is configured
  }

  Future<void> registerToken(String userId) async {
    // No-op until Firebase is configured
  }
}
