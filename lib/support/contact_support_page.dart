import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/support_config.dart';
import '../../core/theme/theme.dart';
import 'services/support_service.dart';

class ContactSupportPage extends StatefulWidget {
  final String? initialMessage;

  const ContactSupportPage({super.key, this.initialMessage});

  @override
  State<ContactSupportPage> createState() => _ContactSupportPageState();
}

class _ContactSupportPageState extends State<ContactSupportPage> {
  final _service = SupportService();
  final _messageCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  List<SupportContact> _contacts = [];
  List<SupportMessage> _messages = [];
  bool _loading = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialMessage != null) {
      _messageCtrl.text = widget.initialMessage!;
    }
    _load();
  }

  @override
  void dispose() {
    _messageCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final contacts = await _service.loadContacts();
    final messages = await _service.fetchMessages();
    if (mounted) {
      setState(() {
        _contacts = contacts;
        _messages = messages;
        _loading = false;
      });
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send() async {
    final text = _messageCtrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    final sent = await _service.sendMessage(text);
    if (sent != null) {
      _messageCtrl.clear();
      setState(() => _messages = [..._messages, sent]);
      _scrollToBottom();
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not send message. Run the support_chat migration in Supabase, or call us directly.',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _launchPhone(String phone) async {
    final uri = Uri.parse('tel:${phone.replaceAll(RegExp(r'\s+'), '')}');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _launchEmail(String email) async {
    final uri = Uri.parse('mailto:$email?subject=WynkWash%20Community%20Support');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Contact Support'),
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.all(16),
                    children: [
                      _ContactsSection(
                        contacts: _contacts,
                        onCall: _launchPhone,
                        onEmail: _launchEmail,
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'In-app chat',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Messages go to WynkWash support. ${SupportConfig.wynkHours}',
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      if (_messages.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Text(
                            'No messages yet. Describe your issue below — payment, subscription, or wash schedule.',
                            style: TextStyle(color: Colors.grey.shade600),
                          ),
                        )
                      else
                        ..._messages.map((m) => _ChatBubble(message: m)),
                    ],
                  ),
                ),
                _ChatInput(
                  controller: _messageCtrl,
                  sending: _sending,
                  onSend: _send,
                ),
              ],
            ),
    );
  }
}

class _ContactsSection extends StatelessWidget {
  final List<SupportContact> contacts;
  final Future<void> Function(String phone) onCall;
  final Future<void> Function(String email) onEmail;

  const _ContactsSection({
    required this.contacts,
    required this.onCall,
    required this.onEmail,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Contact numbers & email',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppTheme.primary,
          ),
        ),
        const SizedBox(height: 10),
        ...contacts.map(
          (c) => Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.role,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.accent,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  c.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primary,
                  ),
                ),
                if (c.phone != null && c.phone!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: () => onCall(c.phone!),
                    child: Row(
                      children: [
                        const Icon(Icons.phone_outlined, size: 18, color: AppTheme.primary),
                        const SizedBox(width: 8),
                        Text(c.phone!, style: const TextStyle(color: AppTheme.primary)),
                      ],
                    ),
                  ),
                ],
                if (c.email != null && c.email!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: () => onEmail(c.email!),
                    child: Row(
                      children: [
                        const Icon(Icons.email_outlined, size: 18, color: AppTheme.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            c.email!,
                            style: const TextStyle(color: AppTheme.primary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final SupportMessage message;

  const _ChatBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final isResident = message.isResident;
    return Align(
      alignment: isResident ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        decoration: BoxDecoration(
          color: isResident ? AppTheme.primary : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: isResident ? null : Border.all(color: Colors.grey.shade200),
        ),
        child: Text(
          message.message,
          style: TextStyle(
            color: isResident ? Colors.white : AppTheme.primary,
            height: 1.35,
          ),
        ),
      ),
    );
  }
}

class _ChatInput extends StatelessWidget {
  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;

  const _ChatInput({
    required this.controller,
    required this.sending,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 8,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(
                  hintText: 'Type your message…',
                  filled: true,
                  fillColor: AppTheme.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: sending ? null : onSend,
              style: IconButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
              ),
              icon: sending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.send_rounded),
            ),
          ],
        ),
      ),
    );
  }
}
