import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/state/notifications_provider.dart';
import '../../../auth/presentation/providers/auth_state_providers.dart';

class SupportContactScreen extends ConsumerStatefulWidget {
  const SupportContactScreen({super.key});

  @override
  ConsumerState<SupportContactScreen> createState() =>
      _SupportContactScreenState();
}

class _SupportContactScreenState extends ConsumerState<SupportContactScreen> {
  static const _bg = Color(0xFFFBF9FF);
  static const _surface = Colors.white;
  static const _ink = Color(0xFF111827);
  static const _muted = Color(0xFF5B6270);
  static const _darkTeal = Color(0xFF0E3436);
  static const _cyanSoft = Color(0xFFCFF5FA);
  static const _line = Color(0xFFE5E3EF);

  static const _topics = [
    'AI Condition Grade Dispute',
    'Local Pickup Meetup Safety',
    'Order Cancellation / Refund',
    'Seller Verification',
  ];

  String _selectedTopic = _topics.first;
  final _orderCodeController = TextEditingController();
  final _messageController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _submitted = false;

  @override
  void dispose() {
    _orderCodeController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final orderCode = _orderCodeController.text.trim();
    final refCode = orderCode.isEmpty ? '' : ' ($orderCode)';
    ref.read(notificationsProvider.notifier).add(
          title: 'Support request received',
          message:
              'Topic: $_selectedTopic$refCode. Thrifty Trust Team will follow up by email.',
          category: AppNotificationCategory.safety,
        );
    setState(() => _submitted = true);
  }

  @override
  Widget build(BuildContext context) {
    final userEmail = ref.watch(currentSupabaseUserProvider)?.email;

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _surface,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
        ),
        title: Text(
          'Contact Thrifty Support',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
      ),
      body: _submitted
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _line),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: _cyanSoft,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Icon(
                          Icons.mark_email_read_outlined,
                          size: 32,
                          color: _darkTeal,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Request submitted',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Topic: $_selectedTopic\nWe logged a confirmation notice in your Notifications inbox${userEmail != null ? ' and will reply to $userEmail' : ''}.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          height: 1.45,
                          color: _muted,
                        ),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _darkTeal,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text('Back to Help Center'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: _line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Topic',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _topics
                              .map(
                                (topic) => ChoiceChip(
                                  label: Text(topic),
                                  selected: _selectedTopic == topic,
                                  selectedColor: _darkTeal,
                                  labelStyle: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _selectedTopic == topic
                                        ? Colors.white
                                        : _ink,
                                  ),
                                  onSelected: (_) =>
                                      setState(() => _selectedTopic = topic),
                                ),
                              )
                              .toList(),
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _orderCodeController,
                          decoration: InputDecoration(
                            labelText: 'Order ID or listing name (optional)',
                            hintText: 'e.g. THR-123456 or Vintage Jacket',
                            filled: true,
                            fillColor: _bg,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _messageController,
                          maxLines: 5,
                          validator: (value) {
                            if (value == null || value.trim().length < 10) {
                              return 'Please describe your issue in at least 10 characters.';
                            }
                            return null;
                          },
                          decoration: InputDecoration(
                            labelText: 'How can we help?',
                            alignLabelWithHint: true,
                            hintText:
                                'Describe the garment grade concern, pickup issue, or question...',
                            filled: true,
                            fillColor: _bg,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton.icon(
                            onPressed: _submit,
                            icon: const Icon(Icons.send_rounded, size: 18),
                            label: Text(
                              'Send to Support',
                              style: GoogleFonts.plusJakartaSans(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _darkTeal,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
