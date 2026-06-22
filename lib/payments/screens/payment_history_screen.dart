import 'package:flutter/material.dart';
import '../../core/theme/theme.dart';
import '../models/payment_models.dart';
import '../repositories/payment_repository.dart';

class PaymentHistoryScreen extends StatefulWidget {
  const PaymentHistoryScreen({super.key});

  @override
  State<PaymentHistoryScreen> createState() => _PaymentHistoryScreenState();
}

class _PaymentHistoryScreenState extends State<PaymentHistoryScreen> {
  final _repo = PaymentRepository();
  List<PaymentTransactionModel> _transactions = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final list = await _repo.fetchHistory();
      if (mounted) setState(() { _transactions = list; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'captured': return Colors.green;
      case 'authorized': return Colors.blue;
      case 'failed': case 'cancelled': return Colors.red;
      case 'refunded': return Colors.orange;
      default: return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Payment History')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, style: const TextStyle(color: Colors.red)),
                    TextButton(onPressed: _load, child: const Text('Retry')),
                  ],
                ))
              : _transactions.isEmpty
                  ? const Center(child: Text('No payments yet'))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _transactions.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          final tx = _transactions[i];
                          return Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: _statusColor(tx.status).withAlpha(30),
                                child: Icon(Icons.receipt_long,
                                    color: _statusColor(tx.status), size: 20),
                              ),
                              title: Text(tx.formattedAmount,
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text(
                                '${tx.purpose} · ${tx.createdAt.toLocal().toString().split('.').first}',
                              ),
                              trailing: Chip(
                                label: Text(tx.status,
                                    style: const TextStyle(fontSize: 11, color: Colors.white)),
                                backgroundColor: _statusColor(tx.status),
                                padding: EdgeInsets.zero,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
