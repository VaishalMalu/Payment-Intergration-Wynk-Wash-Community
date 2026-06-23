import 'package:flutter/material.dart';
import '../../core/theme/theme.dart';

class PaymentFailedView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onCancel;
  final VoidCallback? onContactSupport;

  const PaymentFailedView({
    super.key,
    required this.message,
    required this.onRetry,
    required this.onCancel,
    this.onContactSupport,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 72, color: Colors.red.shade400),
            const SizedBox(height: 20),
            const Text('Payment Failed',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppTheme.primary)),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade600)),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(onPressed: onRetry,
                  child: const Text('Retry Payment', style: TextStyle(fontWeight: FontWeight.w700))),
            ),
            const SizedBox(height: 12),
            if (onContactSupport != null)
              TextButton.icon(
                onPressed: onContactSupport,
                icon: const Icon(Icons.support_agent_outlined),
                label: const Text('Contact Support'),
              ),
            TextButton(onPressed: onCancel, child: const Text('Cancel')),
          ],
        ),
      ),
    );
  }
}
