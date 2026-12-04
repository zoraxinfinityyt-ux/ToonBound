import 'social.dart';

/// A 1-on-1 chat as seen by the signed-in reader [me].
class Conversation {
  const Conversation({
    required this.id,
    required this.other,
    required this.isRequest,
    required this.requestedByMe,
    required this.createdAt,
    this.lastMessage,
    this.lastMessageAt,
    this.lastSentByMe = false,
    this.unread = false,
    this.muted = false,
    this.otherReadAt,
  });

  final String id;
  final Profile other;

  /// A request not yet accepted (see migration 0020).
  final bool isRequest;
  final bool requestedByMe;
  final DateTime createdAt;
  final String? lastMessage;
  final DateTime? lastMessageAt;
  final bool lastSentByMe;
  final bool unread;
  final bool muted;

  /// When the other person last opened the chat, for "Seen".
  final DateTime? otherReadAt;

  /// Requests other people sent me: they live in the Requests box.
  bool get isIncomingRequest => isRequest && !requestedByMe;

  DateTime get sortTime => lastMessageAt ?? createdAt;

  static const select = '*, a:profiles!conversations_user_a_fkey($kAuthorColumns), '
      'b:profiles!conversations_user_b_fkey($kAuthorColumns)';

  factory Conversation.fromJson(Map<String, dynamic> j, String me) {
    final iAmA = j['user_a'] == me;
    DateTime? t(String k) => j[k] == null ? null : DateTime.parse(j[k] as String);
    final lastAt = t('last_message_at');
    final myRead = t(iAmA ? 'a_read_at' : 'b_read_at');
    final sentByMe = j['last_sender_id'] == me;
    return Conversation(
      id: j['id'] as String,
      other: Profile.fromJson((iAmA ? j['b'] : j['a']) as Map<String, dynamic>),
      isRequest: j['status'] == 'request',
      requestedByMe: j['requested_by'] == me,
      createdAt: DateTime.parse(j['created_at'] as String),
      lastMessage: j['last_message'] as String?,
      lastMessageAt: lastAt,
      lastSentByMe: sentByMe,
      unread: lastAt != null && !sentByMe && (myRead == null || myRead.isBefore(lastAt)),
      muted: (iAmA ? j['a_muted'] : j['b_muted']) as bool? ?? false,
      otherReadAt: t(iAmA ? 'b_read_at' : 'a_read_at'),
    );
  }
}

class DirectMessage {
  const DirectMessage({required this.id, required this.conversationId, required this.senderId, required this.body, required this.createdAt});
  final String id;
  final String conversationId;
  final String senderId;
  final String body;
  final DateTime createdAt;

  factory DirectMessage.fromJson(Map<String, dynamic> j) => DirectMessage(
        id: j['id'] as String,
        conversationId: j['conversation_id'] as String,
        senderId: j['sender_id'] as String,
        body: j['body'] as String,
        createdAt: DateTime.parse(j['created_at'] as String),
      );
}
