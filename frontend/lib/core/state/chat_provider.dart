import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/product_model.dart';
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

  Future<void> refreshFromSupabase() async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;

      final rows = await client
          .from('messages')
          .select()
          .order('created_at', ascending: true);
      if (rows.isEmpty) return;

      final prodIds = rows
          .map((r) => r['product_id']?.toString())
          .whereType<String>()
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();

      final productsById = <String, ProductModel>{};
      if (prodIds.isNotEmpty) {
        final prodRows = await client
            .from('products')
            .select()
            .inFilter('id', prodIds);
        for (final row in prodRows) {
          final model = ProductModel.fromSupabase(Map<String, dynamic>.from(row));
          productsById[model.id] = model;
        }
      }

      final grouped = <String, List<Map<String, dynamic>>>{};
      for (final row in rows) {
        final tid = row['thread_id']?.toString() ?? '';
        if (tid.isEmpty) continue;
        grouped.putIfAbsent(tid, () => []).add(Map<String, dynamic>.from(row));
      }

      final synced = <ChatThread>[];
      for (final entry in grouped.entries) {
        final list = entry.value;
        final pid = list.first['product_id']?.toString() ?? '';
        final prodModel = productsById[pid];
        final details = prodModel != null
            ? ProductDetailsData.fromModel(prodModel)
            : ProductDetailsData(
                id: pid,
                name: 'Thrifty Item',
                brand: 'THRIFTY',
                price: '-',
                distance: '',
                rating: '4.9',
                grade: 'Grade A',
                placeholderColor: const Color(0xFFD9E8EA),
                iconColor: const Color(0xFF4F7880),
                icon: Icons.checkroom_rounded,
              );
        final msgs = list
            .map(
              (r) => ChatMessageEntry(
                text: r['body']?.toString() ?? '',
                fromCurrentUser: r['sender_id']?.toString() == user.id,
                sentAt: DateTime.tryParse(r['created_at']?.toString() ?? '') ??
                    DateTime.now(),
              ),
            )
            .toList();
        synced.add(
          ChatThread(
            threadId: entry.key,
            product: details,
            peerName: details.sellerName,
            peerAvatar: details.sellerAvatar,
            messages: List.unmodifiable(msgs),
          ),
        );
      }

      final syncedIds = synced.map((t) => t.threadId).toSet();
      final localOnly = state.where((t) => !syncedIds.contains(t.threadId));
      state = List.unmodifiable([...synced, ...localOnly]);
    } catch (_) {
      // Optional 005_orders_and_chat.sql table not provisioned yet or offline.
    }
  }
}

final chatInboxProvider =
    NotifierProvider<ChatInboxNotifier, List<ChatThread>>(
  ChatInboxNotifier.new,
);
