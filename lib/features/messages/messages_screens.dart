import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/routes.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/messages.dart';
import '../../data/models/social.dart';
import '../../data/repositories/community_repository.dart';
import '../../data/repositories/message_repository.dart';
import '../../state/messages.dart';
import '../../state/providers.dart';
import '../../widgets/community_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/sheets.dart';
import '../../widgets/states.dart';

/// Opens (or starts) a chat with [p] from their profile.
Future<void> openChatWith(BuildContext context, WidgetRef ref, Profile p) async {
  if (!await requireAuth(context, ref, reason: 'to send messages') || !context.mounted) return;
  try {
    final id = await ref.read(messageRepoProvider).start(p.id);
    if (context.mounted) Routes.chat(context, id);
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

/// Chat bubble icon with an unread badge, for the Home header.
class MessagesIconButton extends ConsumerWidget {
  const MessagesIconButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final unread = ref.watch(unreadMessagesProvider);
    return IconButton(
      tooltip: 'Messages',
      onPressed: () => context.push('/messages'),
      icon: Badge(
        isLabelVisible: unread > 0,
        label: Text(unread > 99 ? '99+' : '$unread'),
        backgroundColor: c.accent,
        textColor: c.onAccent,
        child: const Icon(Icons.chat_bubble_outline_rounded),
      ),
    );
  }
}

class MessagesScreen extends ConsumerWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inbox = ref.watch(inboxProvider);
    final all = inbox.value ?? const <Conversation>[];
    final requests = all.where((c) => c.isIncomingRequest).toList();
    final chats = all.where((c) => !c.isIncomingRequest).toList();
    final newRequests = requests.where((c) => c.unread).length;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          leading: const BackOrHome(),
          title: const Text('Messages'),
          bottom: TabBar(tabs: [
            const Tab(text: 'Chats'),
            Tab(text: requests.isEmpty ? 'Requests' : 'Requests ${requests.length}${newRequests > 0 ? ' •' : ''}'),
          ]),
        ),
        body: inbox.isLoading && !inbox.hasValue
            ? const ListSkeleton(count: 6, height: 72)
            : inbox.hasError && !inbox.hasValue
                ? ErrorState(error: inbox.error!, onRetry: () => ref.invalidate(inboxProvider))
                : TabBarView(children: [
                    _ConversationList(
                      items: chats,
                      empty: const EmptyState(
                        glyph: '話',
                        title: 'No chats yet',
                        message: 'Open a reader\'s profile and tap Message. People who follow each other can chat right away; anyone else gets a request.',
                      ),
                    ),
                    _ConversationList(
                      items: requests,
                      empty: const EmptyState(
                        glyph: '便',
                        title: 'No message requests',
                        message: 'When someone you don\'t both follow messages you, it waits here until you accept.',
                      ),
                    ),
                  ]),
      ),
    );
  }
}

class _ConversationList extends ConsumerWidget {
  const _ConversationList({required this.items, required this.empty});
  final List<Conversation> items;
  final Widget empty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    if (items.isEmpty) return empty;
    return RefreshIndicator(
      onRefresh: () => ref.read(inboxProvider.notifier).refresh(),
      child: ListView.separated(
        itemCount: items.length,
        separatorBuilder: (_, _) => Divider(height: 1, color: c.line),
        itemBuilder: (_, i) {
          final conv = items[i];
          final preview = conv.lastMessage == null
              ? (conv.requestedByMe && conv.isRequest ? 'Request sent' : 'Say hi 👋')
              : '${conv.lastSentByMe ? 'You: ' : ''}${conv.lastMessage}';
          return MaxWidth(
            max: 760,
            child: ListTile(
              onTap: () => Routes.chat(context, conv.id),
              leading: Avatar(profile: conv.other, size: 44),
              title: Row(children: [
                Expanded(
                  child: Text(conv.other.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: conv.unread ? FontWeight.w800 : FontWeight.w600)),
                ),
                if (conv.muted) Icon(Icons.notifications_off_outlined, size: 15, color: c.inkFaint),
              ]),
              subtitle: Text(preview,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(color: conv.unread ? c.ink : c.inkMuted)),
              trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(ago(conv.sortTime), style: context.text.labelSmall?.copyWith(color: c.inkFaint)),
                const SizedBox(height: 4),
                if (conv.unread) Container(width: 9, height: 9, decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle)),
              ]),
            ),
          );
        },
      ),
    );
  }
}

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.conversationId});
  final String conversationId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    // The list is reversed: the "top" (older messages) is the max extent.
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300) {
        ref.read(chatProvider(widget.conversationId).notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref.read(chatProvider(widget.conversationId).notifier).send(text);
      _ctrl.clear();
      ref.read(inboxProvider.notifier).refresh();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _respond(bool accept) async {
    try {
      await ref.read(messageRepoProvider).respond(widget.conversationId, accept: accept);
      await ref.read(inboxProvider.notifier).refresh();
      if (!mounted) return;
      if (accept) {
        ref.invalidate(conversationProvider(widget.conversationId));
      } else {
        showSnack(context, 'Request declined');
        context.pop();
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _menu(String action, Conversation conv) async {
    final repo = ref.read(messageRepoProvider);
    try {
      switch (action) {
        case 'mute':
          await repo.setMuted(conv.id, !conv.muted);
          await ref.read(inboxProvider.notifier).refresh();
          ref.invalidate(conversationProvider(conv.id));
        case 'clear':
          if (!await confirm(context,
              title: 'Delete chat?', message: 'This clears the conversation for you. ${conv.other.name} keeps their copy.', action: 'Delete')) {
            return;
          }
          await repo.clear(conv.id);
          await ref.read(inboxProvider.notifier).refresh();
          ref.invalidate(chatProvider(conv.id));
        case 'block':
          if (!mounted) return;
          if (await blockUser(context, ref, conv.other) && mounted) context.pop();
        case 'report':
          if (mounted) showReportSheet(context, ref, ReportTarget.profile, conv.other.id);
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final me = ref.watch(uidProvider);
    final convAsync = ref.watch(conversationProvider(widget.conversationId));
    final chat = ref.watch(chatProvider(widget.conversationId));
    final conv = convAsync.value;

    return Scaffold(
      appBar: AppBar(
        leading: const BackOrHome(),
        titleSpacing: 0,
        title: conv == null
            ? const Text('Chat')
            : InkWell(
                onTap: () => Routes.user(context, conv.other.username),
                child: Row(children: [
                  Avatar(profile: conv.other, size: 34),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(conv.other.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
                      Text('@${conv.other.username}', style: context.text.labelSmall?.copyWith(color: c.inkMuted)),
                    ]),
                  ),
                ]),
              ),
        actions: [
          if (conv != null)
            PopupMenuButton<String>(
              tooltip: 'Chat options',
              onSelected: (a) => _menu(a, conv),
              itemBuilder: (_) => [
                PopupMenuItem(value: 'mute', child: Text(conv.muted ? 'Unmute' : 'Mute')),
                const PopupMenuItem(value: 'clear', child: Text('Delete chat')),
                PopupMenuItem(value: 'block', child: Text('Block @${conv.other.username}')),
                const PopupMenuItem(value: 'report', child: Text('Report this reader')),
              ],
            ),
        ],
      ),
      body: Column(children: [
        if (conv != null && conv.isIncomingRequest)
          _RequestBanner(name: conv.other.name, onAccept: () => _respond(true), onDecline: () => _respond(false))
        else if (conv != null && conv.isRequest && conv.requestedByMe)
          _InfoBanner(text: 'Message request sent. ${conv.other.name} will see your messages once they accept.'),
        Expanded(
          child: chat.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(chatProvider(widget.conversationId))),
            data: (s) {
              if (s.messages.isEmpty) {
                return EmptyState(glyph: '話', title: 'Start the conversation', message: 'Be kind. You can block or report anyone from the menu above.', compact: true);
              }
              final msgs = s.messages.reversed.toList(); // newest first for the reversed list
              final lastMine = s.messages.lastWhere((m) => m.senderId == me, orElse: () => s.messages.first);
              final seen = conv?.otherReadAt != null && lastMine.senderId == me && !conv!.otherReadAt!.isBefore(lastMine.createdAt);
              return ListView.builder(
                controller: _scroll,
                reverse: true,
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter, vertical: Space.md),
                itemCount: msgs.length + (s.loadingMore ? 1 : 0),
                itemBuilder: (_, i) {
                  if (i == msgs.length) return const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()));
                  final m = msgs[i];
                  final older = i + 1 < msgs.length ? msgs[i + 1] : null;
                  final newDay = older == null || !_sameDay(older.createdAt, m.createdAt);
                  return Column(children: [
                    if (newDay) _DayLabel(m.createdAt),
                    _Bubble(
                      message: m,
                      mine: m.senderId == me,
                      status: m.id == lastMine.id && m.senderId == me ? (seen ? 'Seen' : 'Sent') : null,
                    ),
                  ]);
                },
              );
            },
          ),
        ),
        if (conv == null || !conv.isIncomingRequest)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.sm, Space.sm),
              child: MaxWidth(
                max: 820,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: MessageRepository.maxLength,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(hintText: 'Message…', counterText: '', isDense: true),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  IconButton.filled(
                    tooltip: 'Send',
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.send_rounded),
                  ),
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  static bool _sameDay(DateTime a, DateTime b) {
    final x = a.toLocal(), y = b.toLocal();
    return x.year == y.year && x.month == y.month && x.day == y.day;
  }
}

class _Bubble extends ConsumerWidget {
  const _Bubble({required this.message, required this.mine, this.status});
  final DirectMessage message;
  final bool mine;
  final String? status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78 > 560 ? 560 : MediaQuery.sizeOf(context).width * 0.78),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
            GestureDetector(
              onLongPress: mine ? null : () => showReportSheet(context, ref, ReportTarget.message, message.id),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: mine ? c.accent : c.surfaceHigh,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(16),
                    topRight: const Radius.circular(16),
                    bottomLeft: Radius.circular(mine ? 16 : 4),
                    bottomRight: Radius.circular(mine ? 4 : 16),
                  ),
                ),
                child: SelectableText(message.body, style: context.text.bodyMedium?.copyWith(color: mine ? c.onAccent : c.ink)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
              child: Text(
                [DateFormat.jm().format(message.createdAt.toLocal()), ?status].join(' · '),
                style: context.text.labelSmall?.copyWith(color: c.inkFaint),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _DayLabel extends StatelessWidget {
  const _DayLabel(this.at);
  final DateTime at;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.md),
        child: Text(DateFormat.yMMMd().format(at.toLocal()), style: context.text.labelSmall?.copyWith(color: context.mv.inkFaint)),
      );
}

class _RequestBanner extends StatelessWidget {
  const _RequestBanner({required this.name, required this.onAccept, required this.onDecline});
  final String name;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(Space.gutter),
        child: Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$name wants to message you', style: context.text.titleSmall),
            const SizedBox(height: 4),
            Text('You don\'t follow each other. Accept to reply, or decline to delete the request.',
                style: context.text.bodySmall),
            const SizedBox(height: Space.md),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: onDecline, child: const Text('Decline'))),
              const SizedBox(width: Space.sm),
              Expanded(child: FilledButton(onPressed: onAccept, child: const Text('Accept'))),
            ]),
          ]),
        ),
      );
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
        child: Panel(
          child: Row(children: [
            Icon(Icons.schedule_send_outlined, size: 18, color: context.mv.inkMuted),
            const SizedBox(width: Space.sm),
            Expanded(child: Text(text, style: context.text.bodySmall)),
          ]),
        ),
      );
}
