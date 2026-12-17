import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/state/chat_provider.dart';
import '../../../../shared/widgets/app_network_image.dart';
import '../../../product_detail/presentation/screens/product_detail.dart';
import '../../../profile/presentation/screens/seller_store_screen.dart';

const _bg = Color(0xFFFBF9FF);
const _teal = Color(0xFF0E3436);
const _ink = Color(0xFF111827);
const _muted = Color(0xFF5B6270);
const _line = Color(0xFFE5E3EF);

class ChatWithSellerScreen extends ConsumerStatefulWidget {
  const ChatWithSellerScreen({
    super.key,
    required this.product,
    this.threadId,
    this.peerId,
    this.peerName,
    this.peerAvatar,
  });

  final ProductDetailsData product;
  final String? threadId;
  final String? peerId;
  final String? peerName;
  final String? peerAvatar;

  @override
  ConsumerState<ChatWithSellerScreen> createState() =>
      _ChatWithSellerScreenState();
}

class _ChatWithSellerScreenState extends ConsumerState<ChatWithSellerScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final notifier = ref.read(chatInboxProvider.notifier);
      notifier.refreshFromSupabase();
      final thread = notifier.ensureThread(
        widget.product,
        threadId: widget.threadId,
        peerId: widget.peerId,
        peerName: widget.peerName,
        peerAvatar: widget.peerAvatar,
      );
      notifier.markThreadRead(thread.threadId);
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final threads = ref.watch(chatInboxProvider);
    final notifier = ref.read(chatInboxProvider.notifier);
    final threadId = widget.threadId ?? notifier.threadIdFor(product);
    ChatThread? activeThread;
    for (final thread in threads) {
      if (thread.threadId == threadId) {
        activeThread = thread;
        break;
      }
    }

    final isOwnProduct = notifier.isOwnProduct(product);
    final canSend = activeThread != null
        ? notifier.canSendInThread(activeThread)
        : notifier.canInitiateProductChat(product);

    final messages = activeThread?.messages ??
        (isOwnProduct
            ? const <ChatMessageEntry>[]
            : [
                ChatMessageEntry(
                  text:
                      'Hi! Thanks for checking out "${product.name}". Feel free to ask about condition or meetup time.',
                  fromCurrentUser: false,
                  sentAt: DateTime.now(),
                  isSystemGreeting: true,
                ),
              ]);

    final rawName = (widget.peerName != null && widget.peerName!.trim().isNotEmpty)
        ? widget.peerName!.trim()
        : (activeThread != null && activeThread.peerName.trim().isNotEmpty
            ? activeThread.peerName.trim()
            : product.sellerName.trim());
    final peerName = rawName.isEmpty ? (isOwnProduct ? 'Buyer' : 'Seller') : rawName;
    final rawAvatar =
        (widget.peerAvatar != null && widget.peerAvatar!.trim().isNotEmpty)
            ? widget.peerAvatar!.trim()
            : (activeThread != null && activeThread.peerAvatar.trim().isNotEmpty
                ? activeThread.peerAvatar.trim()
                : product.sellerAvatar.trim());
    final peerAvatar = rawAvatar.isEmpty
        ? (peerName.isNotEmpty ? peerName[0].toUpperCase() : 'S')
        : rawAvatar;

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_rounded, color: _ink),
        ),
        titleSpacing: 0,
        title: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: isOwnProduct
              ? null
              : () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SellerStoreScreen(
                        sellerId: product.sellerId,
                        sellerName: peerName,
                        sellerAvatar: peerAvatar,
                        pickupLocation: product.pickupLocation,
                      ),
                    ),
                  ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: _teal,
                child: Text(
                  peerAvatar,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      peerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    Text(
                      isOwnProduct
                          ? 'Buyer · ${product.name}'
                          : 'Seller · ${product.pickupLocation}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 9.5,
                        color: _muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          _productPreview(product),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              itemCount: messages.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) return _safetyNotice();
                final message = messages[index - 1];
                return Align(
                  alignment: message.fromCurrentUser
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 280),
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: message.fromCurrentUser ? _teal : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: message.fromCurrentUser
                          ? null
                          : Border.all(color: _line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            message.text,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              height: 1.4,
                              color: message.fromCurrentUser
                                  ? Colors.white
                                  : _ink,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _formatTime(message.sentAt),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 9,
                            color: message.fromCurrentUser
                                ? Colors.white70
                                : _muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (canSend)
            _composer(isOwnProduct: isOwnProduct)
          else
            _blockedComposerNotice(isOwnProduct: isOwnProduct),
        ],
      ),
    );
  }

  Widget _productPreview(ProductDetailsData product) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 5, 16, 0),
    child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ProductDetailScreen(product: product),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _line),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(11),
                child: SizedBox(
                  width: 43,
                  height: 43,
                  child: product.imageUrl != null && product.imageUrl!.isNotEmpty
                      ? AppNetworkImage(
                          imageUrl: product.imageUrl!,
                          fit: BoxFit.cover,
                          fallback: _thumbFallback(product),
                        )
                      : _thumbFallback(product),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    Text(
                      '${product.price} · ${product.grade}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 10.5,
                        color: _muted,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: _muted, size: 20),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _thumbFallback(ProductDetailsData product) => Container(
    width: 43,
    height: 43,
    decoration: BoxDecoration(
      color: product.placeholderColor,
      borderRadius: BorderRadius.circular(11),
    ),
    child: Icon(product.icon, color: product.iconColor),
  );

  Widget _safetyNotice() => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(11),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF8E8),
      borderRadius: BorderRadius.circular(13),
    ),
    child: Text(
      'For your safety, keep chats and payments on Thrifty. Meet in a public place.',
      textAlign: TextAlign.center,
      style: GoogleFonts.plusJakartaSans(
        fontSize: 10,
        height: 1.4,
        color: const Color(0xFF775719),
      ),
    ),
  );

  Widget _blockedComposerNotice({required bool isOwnProduct}) => SafeArea(
    top: false,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _line)),
      ),
      child: Text(
        isOwnProduct
            ? 'Sellers can only reply after a buyer sends a message about this product.'
            : 'Chat is only available for active product listings.',
        textAlign: TextAlign.center,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: _muted,
        ),
      ),
    ),
  );

  Widget _composer({required bool isOwnProduct}) => SafeArea(
    top: false,
    child: Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _messageController,
              textCapitalization: TextCapitalization.sentences,
              minLines: 1,
              maxLines: 4,
              onSubmitted: (_) => _sendMessage(),
              decoration: InputDecoration(
                hintText: isOwnProduct
                    ? 'Reply to buyer...'
                    : 'Message the seller...',
                hintStyle: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  color: _muted,
                ),
                filled: true,
                fillColor: _bg,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            onPressed: _sendMessage,
            style: IconButton.styleFrom(backgroundColor: _teal),
            icon: const Icon(Icons.send_rounded, size: 18),
          ),
        ],
      ),
    ),
  );

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    _messageController.clear();
    await ref.read(chatInboxProvider.notifier).sendMessage(
          widget.product,
          text,
          threadId: widget.threadId,
          recipientId: widget.peerId,
        );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  String _formatTime(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
}
