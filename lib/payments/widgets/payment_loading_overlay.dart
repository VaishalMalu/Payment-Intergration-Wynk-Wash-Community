import 'package:flutter/material.dart';
import '../../core/theme/theme.dart';

class PaymentLoadingOverlay extends StatelessWidget {
  final String message;
  const PaymentLoadingOverlay({super.key, this.message = 'Processing payment…'});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black54,
      child: Center(
        child: Card(
          margin: const EdgeInsets.all(32),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 48,
                  height: 48,
                  child: CircularProgressIndicator(color: AppTheme.accent, strokeWidth: 3),
                ),
                const SizedBox(height: 20),
                Text(message, textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
