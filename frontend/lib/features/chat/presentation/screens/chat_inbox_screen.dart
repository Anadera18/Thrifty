import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/state/chat_provider.dart';
import '../../../../shared/widgets/app_network_image.dart';
import '../../../orders/presentation/screens/orders_screen.dart';
import 'chat_with_seller_screen.dart';

class ChatInboxScreen extends ConsumerStatefulWidget {
  const ChatInboxScreen({super.key});

  @override
  ConsumerState<ChatInboxScreen> createState() => _ChatInboxScreenState();
}

class _ChatInboxScreenState extends ConsumerState<ChatInboxScreen> {
  static const _bg = Color(0xFFFBF9FF);
  static const _surface = Colors.white;
  static const _ink = Color(0xFF111827);
  static const _muted = Color(0xFF5B6270);
  static const _teal = Color(0xFF0E3436);
  static const _cyanSoft = Color(0xFFCFF5FA);
  static const _line = Color(0xFFE5E3EF);

  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(chatInboxProvider.notifier).refreshFromSupabase();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final threads = ref.watch(chatInboxProvider);
    final query = _searchController.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? threads
        : threads
            .where(
              (t) =>
                  t.peerName.toLowerCase().contains(query) ||
                  t.product.name.toLowerCase().contains(query) ||
                  (t.lastMessage?.text.toLowerCase().contains(query) ?? false),
            )
            .toList();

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
          'Messages',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'My orders',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const OrdersScreen()),
            ),
            icon: const Icon(Icons.receipt_long_outlined, color: _teal),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search seller or item...',
                hintStyle: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color: _muted,
                ),
                prefixIcon: const Icon(Icons.search_rounded, color: _teal),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                        },
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                filled: true,
                fillColor: _surface,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _line),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _line),
                ),
              ),
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                              color: _cyanSoft,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Icon(
                              Icons.chat_bubble_outline_rounded,
                              size: 32,
                              color: _teal,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            threads.isEmpty
                                ? 'No conversations yet'
                                : 'No matching conversations',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            threads.isEmpty
                                ? 'Open any item and tap Message Seller to ask about condition, measurements, or pickup time.'
                                : 'Try another seller name or garment keyword.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12.5,
                              height: 1.45,
                              color: _muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) =>
                        _ThreadCard(thread: filtered[index]),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ThreadCard extends ConsumerWidget {
  const _ThreadCard({required this.thread});

  final ChatThread thread;

  static const _surface = Colors.white;
  static const _ink = Color(0xFF111827);
  static const _muted = Color(0xFF5B6270);
  static const _teal = Color(0xFF0E3436);
  static const _line = Color(0xFFE5E3EF);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final last = thread.lastMessage;
    final timeLabel = last == null
        ? ''
        : '${last.sentAt.hour.toString().padLeft(2, '0')}:${last.sentAt.minute.toString().padLeft(2, '0')}';

    return Material(
      color: _surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          ref.read(chatInboxProvider.notifier).markThreadRead(thread.threadId);
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ChatWithSellerScreen(
                product: thread.product,
                threadId: thread.threadId,
                peerId: thread.peerId,
                peerName: thread.peerName,
                peerAvatar: thread.peerAvatar,
              ),
            ),
          );
        },
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _line),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 23,
                backgroundColor: _teal,
                child: Text(
                  thread.peerAvatar,
                  style: GoogleFonts.plusJakartaSans(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            thread.peerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                          ),
                        ),
                        if (timeLabel.isNotEmpty)
                          Text(
                            timeLabel,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              color: _muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      thread.product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _teal,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      last?.text ?? 'Tap to view conversation',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: _muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (thread.product.imageUrl != null &&
                  thread.product.imageUrl!.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 46,
                    height: 50,
                    child: AppNetworkImage(
                      imageUrl: thread.product.imageUrl!,
                      fit: BoxFit.cover,
                      fallback: _thumbFallback(),
                    ),
                  ),
                )
              else
                _thumbFallback(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _thumbFallback() => Container(
    width: 46,
    height: 50,
    decoration: BoxDecoration(
      color: thread.product.placeholderColor,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Icon(thread.product.icon, color: thread.product.iconColor, size: 22),
  );
}
