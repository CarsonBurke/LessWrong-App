import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/app/view/tab_reselection.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/auth/widgets/sign_in_prompt.dart';
import 'package:lesswrong_app/inbox/cubit/unread_cubit.dart';
import 'package:lesswrong_app/inbox/widgets/conversation_tile.dart';
import 'package:lesswrong_app/inbox/widgets/karma_tab.dart';
import 'package:lesswrong_app/inbox/widgets/notification_tile.dart';
import 'package:lesswrong_app/inbox/widgets/people_picker.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// What has happened that concerns the user.
class InboxPage extends StatelessWidget {
  const InboxPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final userId = context.watchAccountId();
    if (userId == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.tabInbox)),
        body: SignInPrompt(
          icon: Icons.inbox_outlined,
          title: l10n.inboxSignedOutTitle,
          message: l10n.inboxSignedOutMessage,
        ),
      );
    }
    return _Inbox(userId, key: ValueKey(userId));
  }
}

class _Inbox extends StatefulWidget {
  const _Inbox(this.userId, {super.key});

  final String userId;

  @override
  State<_Inbox> createState() => _InboxState();
}

class _InboxState extends State<_Inbox> with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 3, vsync: this)
    ..addListener(() {
      setState(() {});
      _onNotificationsShown();
    });

  /// Whether this is the tab, and the page, being looked at.
  bool _isVisible = false;

  final InboxRepository _inbox = getIt<InboxRepository>();

  late final _notifications = PagedCubit<AppNotification>(
    firstPage: (limit) =>
        _inbox.watchNotifications(widget.userId, limit: limit),
    nextPage: (offset, limit) => _inbox.fetchNotifications(
      widget.userId,
      offset: offset,
      limit: limit,
    ),
    idOf: (notification) => notification.id,
    pageSize: 30,
  );

  late final _conversations = PagedCubit<Conversation>(
    firstPage: (limit) =>
        _inbox.watchConversations(widget.userId, limit: limit),
    nextPage: (offset, limit) => _inbox.fetchConversations(
      widget.userId,
      offset: offset,
      limit: limit,
    ),
    idOf: (conversation) => conversation.id,
    pageSize: 30,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_notifications.load());
    unawaited(_conversations.load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isVisible = TickerMode.valuesOf(context).enabled;
    if (isVisible == _isVisible) return;
    _isVisible = isVisible;
    // Clearing the count rebuilds the bar below, which may be building now.
    if (isVisible) {
      scheduleMicrotask(() {
        if (mounted) _onNotificationsShown();
      });
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    unawaited(_notifications.close());
    unawaited(_conversations.close());
    super.dispose();
  }

  void _openNotification(AppNotification notification) {
    if (!notification.isRead) {
      _notifications.update(
        (items) => [
          for (final item in items)
            if (item.id == notification.id) item.markedRead() else item,
        ],
      );
      // Not worth interrupting over; it will still be there next time.
      _inbox.markNotificationRead(notification.id).ignore();
    }
    final link = notification.link;
    if (link != null) unawaited(openLink(context, link));
  }

  /// The list is on screen, so everything in it has now been seen. What was
  /// new stays marked until the list is next loaded.
  void _onNotificationsShown() {
    final state = _notifications.state;
    final unread = context.read<UnreadCubit>();
    if (!_isVisible ||
        _tabs.index != 0 ||
        unread.state == 0 ||
        state.isLoading ||
        state.error != null) {
      return;
    }
    final newest = state.items.firstOrNull?.createdAt;
    if (newest == null) return;
    unread.clear();
    // Should this fail, the count comes back.
    _inbox.markNotificationsSeen(widget.userId, newest).ignore();
  }

  Future<void> _openConversation(Conversation conversation) async {
    await openLocation(context, conversation.location);
    // It has been read, and may have a new last message.
    if (mounted) unawaited(_conversations.load());
  }

  Future<void> _startConversation() async {
    final person = await showPeoplePicker(context);
    if (person == null || !mounted) return;
    await openConversationWith(context, person.id);
    if (mounted) unawaited(_conversations.load());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final unread = context.watch<UnreadCubit>().state;
    return MultiBlocListener(
      listeners: [
        // Something new has come in.
        BlocListener<UnreadCubit, int>(
          listenWhen: (previous, current) => current > previous,
          listener: (_, _) {
            unawaited(_notifications.load());
            unawaited(_conversations.load());
          },
        ),
        BlocListener<PagedCubit<AppNotification>, PagedState<AppNotification>>(
          bloc: _notifications,
          listener: (_, _) => _onNotificationsShown(),
        ),
      ],
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.tabInbox),
          bottom: TabBar(
            controller: _tabs,
            // Three equal tabs would leave too little room for a label and
            // its count.
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              _CountedTab(l10n.inboxNotifications, unread),
              BlocSelector<
                PagedCubit<Conversation>,
                PagedState<Conversation>,
                int
              >(
                bloc: _conversations,
                selector: (state) => state.items
                    .where((conversation) => conversation.hasUnread)
                    .length,
                builder: (_, count) => _CountedTab(l10n.inboxMessages, count),
              ),
              Tab(text: l10n.inboxKarma),
            ],
          ),
        ),
        floatingActionButton: _tabs.index == 1
            ? FloatingActionButton(
                heroTag: null,
                tooltip: l10n.messageNew,
                onPressed: _startConversation,
                child: const Icon(Icons.edit_rounded),
              )
            : null,
        body: TabBarView(
          controller: _tabs,
          children: [
            BlocProvider.value(
              value: _notifications,
              child: _InboxList<AppNotification>(
                isActive: _tabs.index == 0,
                emptyIcon: Icons.notifications_none_rounded,
                emptyTitle: l10n.notificationsEmpty,
                itemBuilder: (_, notification) => NotificationTile(
                  notification,
                  onTap: () => _openNotification(notification),
                ),
              ),
            ),
            BlocProvider.value(
              value: _conversations,
              child: _InboxList<Conversation>(
                isActive: _tabs.index == 1,
                emptyIcon: Icons.chat_bubble_outline_rounded,
                emptyTitle: l10n.messagesEmpty,
                itemBuilder: (_, conversation) => ConversationTile(
                  conversation,
                  userId: widget.userId,
                  onTap: () => _openConversation(conversation),
                ),
              ),
            ),
            const KarmaTab(),
          ],
        ),
      ),
    );
  }
}

class _CountedTab extends StatelessWidget {
  const _CountedTab(this.label, this.count);

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) => Tab(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label),
        if (count > 0)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Badge.count(count: count),
          ),
      ],
    ),
  );
}

class _InboxList<T> extends StatefulWidget {
  const _InboxList({
    required this.isActive,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.itemBuilder,
    super.key,
  });

  final bool isActive;
  final IconData emptyIcon;
  final String emptyTitle;
  final Widget Function(BuildContext context, T item) itemBuilder;

  @override
  State<_InboxList<T>> createState() => _InboxListState<T>();
}

class _InboxListState<T> extends State<_InboxList<T>>
    with AutomaticKeepAliveClientMixin {
  final _scroll = ScrollController();

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ScrollsToTopOnReselect(
      controller: _scroll,
      isActive: widget.isActive,
      onAlreadyAtTop: context.read<PagedCubit<T>>().load,
      child: PagedView<T>(
        controller: _scroll,
        hasDividers: false,
        emptyIcon: widget.emptyIcon,
        emptyTitle: widget.emptyTitle,
        itemBuilder: widget.itemBuilder,
      ),
    );
  }
}
