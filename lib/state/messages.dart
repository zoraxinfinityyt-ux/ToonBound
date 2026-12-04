import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/backend.dart';
import '../core/env.dart';
import '../data/models/messages.dart';
import '../data/repositories/message_repository.dart';
import 'providers.dart';

final messageRepoProvider = Provider((ref) => MessageRepository());

/// My chats, newest first, kept live with Realtime.
class InboxNotifier extends AsyncNotifier<List<Conversation>> {
  RealtimeChannel? _channel;
  Timer? _debounce;

  @override
  Future<List<Conversation>> build() async {
    final uid = ref.watch(uidProvider);
    ref.onDispose(() {
      _debounce?.cancel();
      final c = _channel;
      if (c != null) sb.removeChannel(c);
      _channel = null;
    });
    if (uid == null || !Env.hasBackend) return const [];
    try {
      _channel = ref.read(messageRepoProvider).watchInbox(() {
        _debounce?.cancel();
        _debounce = Timer(const Duration(milliseconds: 300), refresh);
      });
    } catch (e) {
      debugPrint('realtime unavailable: $e');
    }
    return ref.read(messageRepoProvider).inbox();
  }

  Future<void> refresh() async {
    try {
      final fresh = await ref.read(messageRepoProvider).inbox();
      if (ref.mounted) state = AsyncData(fresh);
    } catch (_) {
      // Keep showing what we have; the next change retries.
    }
  }
}

final inboxProvider = AsyncNotifierProvider<InboxNotifier, List<Conversation>>(InboxNotifier.new);

/// Unread chats plus new requests, for the Messages badge. Muted chats don't count.
final unreadMessagesProvider = Provider<int>((ref) {
  final list = ref.watch(inboxProvider).value ?? const <Conversation>[];
  return list.where((c) => c.unread && !c.muted).length;
});

/// One chat's header data (the other reader, request state, "Seen").
final conversationProvider = FutureProvider.autoDispose.family<Conversation, String>((ref, id) async {
  final fromInbox = ref.watch(inboxProvider).value?.where((c) => c.id == id).firstOrNull;
  return fromInbox ?? ref.read(messageRepoProvider).conversation(id);
});

class ChatState {
  const ChatState({this.messages = const [], this.hasMore = true, this.loadingMore = false});

  /// Oldest first.
  final List<DirectMessage> messages;
  final bool hasMore;
  final bool loadingMore;

  ChatState copyWith({List<DirectMessage>? messages, bool? hasMore, bool? loadingMore}) =>
      ChatState(messages: messages ?? this.messages, hasMore: hasMore ?? this.hasMore, loadingMore: loadingMore ?? this.loadingMore);
}

/// The open chat: loads the latest page, appends new messages live, marks read.
class ChatNotifier extends AsyncNotifier<ChatState> {
  ChatNotifier(this.conversationId);
  final String conversationId;
  RealtimeChannel? _channel;

  MessageRepository get _repo => ref.read(messageRepoProvider);

  @override
  Future<ChatState> build() async {
    ref.onDispose(() {
      final c = _channel;
      if (c != null) sb.removeChannel(c);
      _channel = null;
    });
    final page = await _repo.messages(conversationId);
    try {
      _channel = _repo.watchMessages(conversationId, _add);
    } catch (e) {
      debugPrint('realtime unavailable: $e');
    }
    unawaited(_markRead());
    return ChatState(messages: page.reversed.toList(), hasMore: page.length == MessageRepository.pageSize);
  }

  void _add(DirectMessage m) {
    final s = state.value;
    if (s == null || s.messages.any((x) => x.id == m.id)) return;
    state = AsyncData(s.copyWith(messages: [...s.messages, m]));
    if (m.senderId != ref.read(uidProvider)) unawaited(_markRead());
  }

  Future<void> _markRead() async {
    try {
      await _repo.markRead(conversationId);
    } catch (_) {}
  }

  Future<void> send(String body) async {
    final m = await _repo.send(conversationId, body);
    _add(m);
  }

  Future<void> loadMore() async {
    final s = state.value;
    if (s == null || !s.hasMore || s.loadingMore || s.messages.isEmpty) return;
    state = AsyncData(s.copyWith(loadingMore: true));
    try {
      final older = await _repo.messages(conversationId, before: s.messages.first.createdAt);
      state = AsyncData(ChatState(
        messages: [...older.reversed, ...s.messages],
        hasMore: older.length == MessageRepository.pageSize,
      ));
    } catch (_) {
      state = AsyncData(s.copyWith(loadingMore: false));
    }
  }
}

final chatProvider = AsyncNotifierProvider.autoDispose.family<ChatNotifier, ChatState, String>(ChatNotifier.new);
