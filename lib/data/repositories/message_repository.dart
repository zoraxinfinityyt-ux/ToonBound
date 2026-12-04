import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/backend.dart';
import '../models/messages.dart';

/// Direct messages. Every write goes through the database functions in
/// migration 0020, which enforce requests, blocks and rate limits.
class MessageRepository {
  static const maxLength = 2000;
  static const pageSize = 50;

  Future<List<Conversation>> inbox() => guard(() async {
        final me = requireUid();
        final rows = await sb.from('conversations').select(Conversation.select).limit(300);
        final list = [for (final r in rows) Conversation.fromJson(r, me)]
          ..sort((a, b) => b.sortTime.compareTo(a.sortTime));
        return list;
      });

  Future<Conversation> conversation(String id) => guard(() async {
        final row = await sb.from('conversations').select(Conversation.select).eq('id', id).single();
        return Conversation.fromJson(row, requireUid());
      });

  /// Opens the chat with [userId] (creating it, or a request, if needed).
  Future<String> start(String userId) =>
      guard(() async => (await sb.rpc('start_conversation', params: {'other': userId})) as String);

  /// Newest first; pass [before] to page back.
  Future<List<DirectMessage>> messages(String conversationId, {DateTime? before}) => guard(() async {
        var q = sb.from('messages').select().eq('conversation_id', conversationId);
        if (before != null) q = q.lt('created_at', before.toUtc().toIso8601String());
        final rows = await q.order('created_at', ascending: false).limit(pageSize);
        return [for (final r in rows) DirectMessage.fromJson(r)];
      });

  Future<DirectMessage> send(String conversationId, String body) => guard(() async {
        final row = await sb.rpc('send_message', params: {'conv': conversationId, 'body': body.trim()});
        return DirectMessage.fromJson(row as Map<String, dynamic>);
      });

  Future<void> respond(String conversationId, {required bool accept}) =>
      guard(() => sb.rpc('respond_to_request', params: {'conv': conversationId, 'accept': accept}));

  Future<void> markRead(String conversationId) => guard(() => sb.rpc('mark_conversation_read', params: {'conv': conversationId}));

  Future<void> setMuted(String conversationId, bool muted) =>
      guard(() => sb.rpc('set_conversation_muted', params: {'conv': conversationId, 'muted': muted}));

  /// Deletes the chat history for me only.
  Future<void> clear(String conversationId) => guard(() => sb.rpc('clear_conversation', params: {'conv': conversationId}));

  /// Any change to my chats (RLS limits events to chats I'm in).
  RealtimeChannel watchInbox(void Function() onChange) => sb
      .channel('inbox:${requireUid()}')
      .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'conversations', callback: (_) => onChange())
      .subscribe();

  RealtimeChannel watchMessages(String conversationId, void Function(DirectMessage) onInsert) => sb
      .channel('chat:$conversationId')
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'messages',
        filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'conversation_id', value: conversationId),
        callback: (p) => onInsert(DirectMessage.fromJson(p.newRecord)),
      )
      .subscribe();
}
