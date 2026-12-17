import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/product_model.dart';
import '../../features/product_detail/presentation/screens/product_detail.dart';

class ChatMessageEntry {
  const ChatMessageEntry({
    required this.text,
    required this.fromCurrentUser,
    required this.sentAt,
    this.isSystemGreeting = false,
  });

  final String text;
  final bool fromCurrentUser;
  final DateTime sentAt;
  final bool isSystemGreeting;
}

class ChatThread {
  const ChatThread({
    required this.threadId,
    required this.product,
    required this.peerName,
    required this.peerAvatar,
    required this.messages,
    this.peerId = '',
    this.unreadCount = 0,
  });

  final String threadId;
  final ProductDetailsData product;
  final String peerName;
  final String peerAvatar;
  final List<ChatMessageEntry> messages;
  final String peerId;
  final int unreadCount;

  ChatMessageEntry? get lastMessage =>
      messages.isEmpty ? null : messages.last;

  bool get hasBuyerMessage =>
      messages.any((m) => !m.isSystemGreeting);

  ChatThread copyWith({
    List<ChatMessageEntry>? messages,
    int? unreadCount,
    String? peerId,
    String? peerName,
    String? peerAvatar,
  }) => ChatThread(
    threadId: threadId,
    product: product,
    peerName: peerName ?? this.peerName,
    peerAvatar: peerAvatar ?? this.peerAvatar,
    messages: messages ?? this.messages,
    peerId: peerId ?? this.peerId,
    unreadCount: unreadCount ?? this.unreadCount,
  );
}

class ChatInboxNotifier extends Notifier<List<ChatThread>> {
  RealtimeChannel? _channel;
  String? _subscribedUserId;

  @override
  List<ChatThread> build() {
    ref.onDispose(() {
      _unsubscribeRealtime();
    });
    return const <ChatThread>[];
  }

  User? _safeCurrentUser() {
    try {
      return Supabase.instance.client.auth.currentUser;
    } catch (_) {
      return null;
    }
  }

  bool isOwnProduct(ProductDetailsData product) {
    final user = _safeCurrentUser();
    if (user == null || product.sellerId.isEmpty) return false;
    return user.id == product.sellerId;
  }

  bool canInitiateProductChat(ProductDetailsData product) {
    if (product.id.trim().isEmpty) return false;
    if (isOwnProduct(product)) return false;
    return true;
  }

  bool canSendInThread(ChatThread thread) {
    if (thread.product.id.trim().isEmpty) return false;
    final user = _safeCurrentUser();
    if (user == null) return !isOwnProduct(thread.product);
    if (thread.peerId.isNotEmpty && thread.peerId == user.id) return false;
    // Seller cannot initiate a conversation on their own; they can only reply
    // once a buyer has started the product thread.
    if (thread.product.sellerId == user.id) {
      return thread.messages.any((m) => !m.fromCurrentUser && !m.isSystemGreeting);
    }
    return true;
  }

  String threadIdFor(
    ProductDetailsData product, {
    String? buyerId,
  }) {
    final seller = product.sellerId.isNotEmpty
        ? product.sellerId
        : product.sellerName;
    final buyer = (buyerId != null && buyerId.isNotEmpty)
        ? buyerId
        : (_safeCurrentUser()?.id ?? 'buyer');
    final prod = product.id.isNotEmpty ? product.id : product.name;
    return '${seller}__${buyer}__$prod';
  }

  ChatThread ensureThread(
    ProductDetailsData product, {
    String? threadId,
    String? peerId,
    String? peerName,
    String? peerAvatar,
  }) {
    final tid = threadId ?? threadIdFor(product);
    for (final existing in state) {
      if (existing.threadId == tid) return existing;
    }
    final resolvedPeerId = (peerId != null && peerId.isNotEmpty)
        ? peerId
        : product.sellerId;
    final resolvedName = (peerName != null && peerName.trim().isNotEmpty)
        ? peerName.trim()
        : (product.sellerName.trim().isEmpty
            ? 'Seller'
            : product.sellerName.trim());
    final resolvedAvatar = (peerAvatar != null && peerAvatar.trim().isNotEmpty)
        ? peerAvatar.trim()
        : (resolvedName.isNotEmpty ? resolvedName[0].toUpperCase() : 'S');

    final isSellerViewing = isOwnProduct(product);
    final thread = ChatThread(
      threadId: tid,
      product: product,
      peerId: resolvedPeerId,
      peerName: resolvedName,
      peerAvatar: resolvedAvatar,
      messages: isSellerViewing
          ? const []
          : [
              ChatMessageEntry(
                text:
                    'Hi! Thanks for checking out "${product.name}". Feel free to ask about condition or meetup time.',
                fromCurrentUser: false,
                sentAt: DateTime.now(),
                isSystemGreeting: true,
              ),
            ],
    );
    // Do not persist an empty seller-side thread into inbox state.
    if (!isSellerViewing) {
      state = List.unmodifiable([thread, ...state]);
    }
    return thread;
  }

  void markThreadRead(String threadId) {
    state = List.unmodifiable(
      state.map((t) => t.threadId == threadId ? t.copyWith(unreadCount: 0) : t),
    );
  }

  Future<void> sendMessage(
    ProductDetailsData product,
    String text, {
    String? threadId,
    String? recipientId,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    if (product.id.trim().isEmpty) return;

    final user = _safeCurrentUser();
    final thread = ensureThread(
      product,
      threadId: threadId,
      peerId: recipientId,
    );

    if (user != null) {
      final targetRecipient = (recipientId != null && recipientId.isNotEmpty)
          ? recipientId
          : (thread.peerId.isNotEmpty ? thread.peerId : product.sellerId);
      if (targetRecipient.isEmpty || targetRecipient == user.id) return;
      if (product.sellerId == user.id &&
          !thread.messages.any((m) => !m.fromCurrentUser && !m.isSystemGreeting)) {
        return;
      }
    } else if (isOwnProduct(product)) {
      return;
    }

    final nextMessages = [
      ...thread.messages,
      ChatMessageEntry(
        text: trimmed,
        fromCurrentUser: true,
        sentAt: DateTime.now(),
      ),
    ];

    final updated = thread.copyWith(
      messages: List.unmodifiable(nextMessages),
      unreadCount: 0,
    );
    state = List.unmodifiable([
      updated,
      ...state.where((t) => t.threadId != thread.threadId),
    ]);

    try {
      final client = Supabase.instance.client;
      if (user != null) {
        final targetRecipient = (recipientId != null && recipientId.isNotEmpty)
            ? recipientId
            : (thread.peerId.isNotEmpty ? thread.peerId : product.sellerId);
        await client.from('messages').insert({
          'thread_id': thread.threadId,
          'product_id': product.id,
          'sender_id': user.id,
          'recipient_id': targetRecipient,
          'body': trimmed,
        });
      }
    } catch (_) {
      // Optional offline/RLS guard; realtime refresh reconciles state.
    }
  }

  void startRealtime() {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;
      if (_channel != null && _subscribedUserId == user.id) return;

      _unsubscribeRealtime();
      _subscribedUserId = user.id;

      _channel = client
          .channel('public:messages:${user.id}')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'messages',
            callback: (payload) {
              final row = payload.newRecord;
              final senderId = row['sender_id']?.toString() ?? '';
              final recipientId = row['recipient_id']?.toString() ?? '';
              if (senderId != user.id && recipientId != user.id) return;
              refreshFromSupabase(markUnreadForThreadId: senderId != user.id
                  ? row['thread_id']?.toString()
                  : null);
            },
          )
          .subscribe();
    } catch (_) {
      // Supabase not initialized in widget tests.
    }
  }

  void _unsubscribeRealtime() {
    try {
      if (_channel != null) {
        Supabase.instance.client.removeChannel(_channel!);
      }
    } catch (_) {
      // Ignore cleanup errors.
    }
    _channel = null;
    _subscribedUserId = null;
  }

  Future<void> refreshFromSupabase({String? markUnreadForThreadId}) async {
    startRealtime();
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;

      final rows = await client
          .from('messages')
          .select()
          .or('sender_id.eq.${user.id},recipient_id.eq.${user.id}')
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

      final peerIds = <String>{};
      for (final r in rows) {
        final s = r['sender_id']?.toString() ?? '';
        final rec = r['recipient_id']?.toString() ?? '';
        final peer = s == user.id ? rec : s;
        if (peer.isNotEmpty && peer != user.id) {
          peerIds.add(peer);
        }
      }

      final peerNames = <String, String>{};
      if (peerIds.isNotEmpty) {
        try {
          final profRows = await client
              .from('profiles')
              .select('id, display_name')
              .inFilter('id', peerIds.toList());
          for (final p in profRows) {
            final pid = p['id']?.toString() ?? '';
            final name = p['display_name']?.toString().trim() ?? '';
            if (pid.isNotEmpty && name.isNotEmpty) {
              peerNames[pid] = name;
            }
          }
        } catch (_) {
          // Optional profiles lookup fallback.
        }
      }

      final grouped = <String, List<Map<String, dynamic>>>{};
      for (final row in rows) {
        final tid = row['thread_id']?.toString() ?? '';
        if (tid.isEmpty) continue;
        grouped.putIfAbsent(tid, () => []).add(Map<String, dynamic>.from(row));
      }

      final existingById = {for (final t in state) t.threadId: t};
      final synced = <ChatThread>[];
      for (final entry in grouped.entries) {
        final list = entry.value;
        final pid = list.first['product_id']?.toString() ?? '';
        final prodModel = productsById[pid];
        if (prodModel == null) continue;
        final details = ProductDetailsData.fromModel(prodModel);

        String peerId = '';
        for (final r in list) {
          final s = r['sender_id']?.toString() ?? '';
          final rec = r['recipient_id']?.toString() ?? '';
          final candidate = s == user.id ? rec : s;
          if (candidate.isNotEmpty && candidate != user.id) {
            peerId = candidate;
            break;
          }
        }
        if (peerId.isEmpty || peerId == user.id) continue;

        final isSeller = prodModel.sellerId == user.id;
        final resolvedPeerName = isSeller
            ? (peerNames[peerId] ?? 'Buyer')
            : (details.sellerName.trim().isNotEmpty
                ? details.sellerName.trim()
                : (peerNames[peerId] ?? 'Seller'));
        final resolvedPeerAvatar = resolvedPeerName.isNotEmpty
            ? resolvedPeerName[0].toUpperCase()
            : (isSeller ? 'B' : 'S');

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

        final prev = existingById[entry.key];
        final prevUnread = prev?.unreadCount ?? 0;
        final nextUnread = markUnreadForThreadId == entry.key
            ? prevUnread + 1
            : prevUnread;

        synced.add(
          ChatThread(
            threadId: entry.key,
            product: details,
            peerId: peerId,
            peerName: resolvedPeerName,
            peerAvatar: resolvedPeerAvatar,
            messages: List.unmodifiable(msgs),
            unreadCount: nextUnread,
          ),
        );
      }

      synced.sort((a, b) {
        final ta = a.lastMessage?.sentAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final tb = b.lastMessage?.sentAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return tb.compareTo(ta);
      });

      final syncedIds = synced.map((t) => t.threadId).toSet();
      final localOnly = state.where((t) => !syncedIds.contains(t.threadId));
      state = List.unmodifiable([...synced, ...localOnly]);
    } catch (_) {
      // Optional table not provisioned yet or offline.
    }
  }
}

final chatInboxProvider =
    NotifierProvider<ChatInboxNotifier, List<ChatThread>>(
  ChatInboxNotifier.new,
);
