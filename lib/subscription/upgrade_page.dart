import 'package:flutter/material.dart';
import '../core/theme/theme.dart';

/// Upgrade page is no longer used — single plan model has no upgrade path.
/// This page redirects to plan selection for renewal.
class UpgradePage extends StatelessWidget {
  const UpgradePage({super.key});

  @override
  Widget build(BuildContext context) {
    // Redirect to plan selection
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Navigator.of(context).pushReplacementNamed('/subscription/plans');
    });
    return const Scaffold(
      backgroundColor: AppTheme.surface,
      body: Center(child: CircularProgressIndicator()),
    );
  }
}
