import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/product_detail/presentation/screens/product_detail.dart';

class ChatMessageEntry {
  const ChatMessageEntry({
    required this.text,
    required this.fromCurrentUser,
    required this.sentAt,
  });

  final String text;
  final bool fromCurrentUser;
  final DateTime sentAt;
}

class ChatThread {
  const ChatThread({
    required this.threadId,
    required this.product,
    required this.peerName,
    required this.peerAvatar,
    required this.messages,
    this.unreadCount = 0,
  });

  final String threadId;
  final ProductDetailsData product;
  final String peerName;
  final String peerAvatar;
  final List<ChatMessageEntry> messages;
  final int unreadCount;

  ChatMessageEntry? get lastMessage =>
      messages.isEmpty ? null : messages.last;

  ChatThread copyWith({
    List<ChatMessageEntry>? messages,
    int? unreadCount,
  }) => ChatThread(
    threadId: threadId,
    product: product,
    peerName: peerName,
    peerAvatar: peerAvatar,
    messages: messages ?? this.messages,
    unreadCount: unreadCount ?? this.unreadCount,
  );
}

class ChatInboxNotifier extends Notifier<List<ChatThread>> {
  @override
  List<ChatThread> build() => const <ChatThread>[];

  String threadIdFor(ProductDetailsData product) {
    final seller = product.sellerId.isNotEmpty
        ? product.sellerId
        : product.sellerName;
    final prod = product.id.isNotEmpty ? product.id : product.name;
    return '${seller}__$prod';
  }

  ChatThread ensureThread(ProductDetailsData product) {
    final tid = threadIdFor(product);
    for (final existing in state) {
      if (existing.threadId == tid) return existing;
    }
    final sellerName =
        product.sellerName.trim().isEmpty ? 'Seller' : product.sellerName.trim();
    final thread = ChatThread(
      threadId: tid,
      product: product,
      peerName: sellerName,
      peerAvatar: product.sellerAvatar,
      messages: [
        ChatMessageEntry(
          text:
              'Hi! Thanks for checking out "${product.name}". Feel free to ask about condition or meetup time.',
          fromCurrentUser: false,
          sentAt: DateTime.now(),
        ),
      ],
    );
    state = List.unmodifiable([thread, ...state]);
    return thread;
  }

  void markThreadRead(String threadId) {
    state = List.unmodifiable(
      state.map((t) => t.threadId == threadId ? t.copyWith(unreadCount: 0) : t),
    );
  }

  Future<void> sendMessage(ProductDetailsData product, String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final thread = ensureThread(product);
    final nextMessages = [
      ...thread.messages,
      ChatMessageEntry(
        text: trimmed,
        fromCurrentUser: true,
        sentAt: DateTime.now(),
      ),
    ];

    final updated = thread.copyWith(messages: List.unmodifiable(nextMessages), unreadCount: 0);
    state = List.unmodifiable([
      updated,
      ...state.where((t) => t.threadId != thread.threadId),
    ]);

    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user != null) {
        await client.from('messages').insert({
          'thread_id': thread.threadId,
          'product_id': product.id.isNotEmpty ? product.id : null,
          'sender_id': user.id,
          'recipient_id': product.sellerId.isNotEmpty ? product.sellerId : null,
          'body': trimmed,
        });
      }
    } catch (_) {
      // Optional table not provisioned yet; in-app thread remains active.
    }
  }
}

final chatInboxProvider =
    NotifierProvider<ChatInboxNotifier, List<ChatThread>>(
  ChatInboxNotifier.new,
);
