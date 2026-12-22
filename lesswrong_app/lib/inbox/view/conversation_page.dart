import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' as intl;
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/compose/markdown_field.dart';
import 'package:lesswrong_app/content/widgets/content_view.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/voting.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

typedef _Thread = ({Conversation conversation, List<Message> messages});

/// A private conversation.
class ConversationPage extends StatefulWidget {
  const ConversationPage(this.conversationId, {super.key});

  final String conversationId;

  @override
  State<ConversationPage> createState() => _ConversationPageState();
}

class _ConversationPageState extends State<ConversationPage> {
  /// How often to look for an answer while the conversation is on screen.
  static const _pollInterval = Duration(seconds: 20);

  final InboxRepository _inbox = getIt<InboxRepository>();
  late final DraftStore _drafts = getIt(param1: context.account?.id);
  late final _cubit = ResourceCubit<_Thread>(
    () => _inbox.watchConversation(widget.conversationId),
  );
  late final DraftKey _draftKey = DraftKey.message(widget.conversationId);
  final _text = TextEditingController();
  late final Timer _poll;
  late final AppLifecycleListener _lifecycle;
  final Outbox _outbox = getIt<Outbox>();
  Timer? _autosave;

  /// What was kept is back in the text field. Until then nothing can be
  /// typed, or it would be in the way.
  bool _isRestored = false;

  /// What is on its way, already gone from the text field.
  String? _outgoing;

  /// Why the last message did not go out.
  ApiException? _sendError;

  /// Everything not known to have arrived. That is what gets kept.
  String get _unsent => [
    ?_outgoing,
    if (_text.text.isNotEmpty) _text.text,
  ].join('\n\n');

  /// The latest message reported as read.
  String? _seenId;

  @override
  void initState() {
    super.initState();
    unawaited(_cubit.load());
    unawaited(_restoreDraft());
    _poll = Timer.periodic(_pollInterval, (_) => _refresh());
    _lifecycle = AppLifecycleListener(onResume: _refresh);
  }

  @override
  void dispose() {
    _poll.cancel();
    _lifecycle.dispose();
    _autosave?.cancel();
    if (_isRestored) unawaited(_drafts.write(_draftKey, _unsent));
    _text.dispose();
    unawaited(_cubit.close());
    super.dispose();
  }

  Future<void> _restoreDraft() async {
    // Left while sending, and back already.
    await _outbox.settled(_draftKey);
    final draft = await _drafts.read(_draftKey);
    if (!mounted) return;
    if (draft != null) _text.text = draft;
    setState(() => _isRestored = true);
    _text.addListener(() {
      _autosave?.cancel();
      _autosave = Timer(
        const Duration(milliseconds: 600),
        () => _drafts.write(_draftKey, _unsent),
      );
    });
  }

  void _refresh() {
    final isOpen =
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused;
    if (isOpen && !_cubit.state.isLoading) unawaited(_cubit.load());
  }

  void _onLoaded(BuildContext context, ResourceState<_Thread> state) {
    final latest = state.data?.messages.lastOrNull?.id;
    if (state.cachedAt != null || latest == null || latest == _seenId) return;
    _seenId = latest;
    _inbox.markConversationRead(widget.conversationId).ignore();
  }

  Future<void> _send() => _outbox.send(_draftKey, _deliver);

  Future<void> _deliver() async {
    final markdown = _text.text.trim();
    if (markdown.isEmpty || _outgoing != null) return;
    setState(() {
      _outgoing = markdown;
      _sendError = null;
    });
    _text.clear();
    try {
      final message = await _inbox.sendMessage(widget.conversationId, markdown);
      if (!mounted) {
        // Leaving kept a copy, in case this failed.
        final kept = await _drafts.read(_draftKey);
        if (kept == markdown) await _drafts.discard(_draftKey);
        return;
      }
      setState(() => _outgoing = null);
      await _drafts.write(_draftKey, _text.text);
      if (!mounted) return;
      _cubit.update(
        (thread) => (
          conversation: thread.conversation,
          messages: [...thread.messages, message],
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      final restored = _unsent;
      setState(() {
        _outgoing = null;
        _sendError = error;
      });
      _text.text = restored;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final userId = context.watchAccountId();
    return BlocProvider.value(
      value: _cubit,
      child: BlocConsumer<ResourceCubit<_Thread>, ResourceState<_Thread>>(
        listener: _onLoaded,
        builder: (context, state) {
          final thread = state.data;
          final error = state.error;
          final others =
              thread?.conversation.participants
                  .where((user) => user.id != userId)
                  .toList() ??
              const [];
          return Scaffold(
            appBar: AppBar(
              title: InkWell(
                onTap: others.length == 1
                    ? () => context.push(others.single.location)
                    : null,
                child: Text(
                  thread?.conversation.titleFor(userId ?? '') ??
                      l10n.inboxMessages,
                ),
              ),
            ),
            body: Column(
              children: [
                if (thread != null && error != null)
                  StaleNotice(
                    error: error,
                    cachedAt: state.cachedAt,
                    onRetry: _cubit.load,
                  ),
                Expanded(
                  child: thread == null
                      ? error == null
                            ? const Center(child: BrandedProgressIndicator())
                            : AppErrorView(error: error, onRetry: _cubit.load)
                      : _MessageList(thread.messages, userId: userId),
                ),
                _MessageField(
                  controller: _text,
                  isSending: _outgoing != null || !_isRestored,
                  isEnabled: _isRestored,
                  error: _sendError,
                  onSend: thread == null ? null : _send,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MessageList extends StatelessWidget {
  const _MessageList(this.messages, {required this.userId});

  final List<Message> messages;
  final String? userId;

  /// Messages this close together from one person read as one turn.
  static const _sameTurn = Duration(minutes: 5);

  @override
  Widget build(BuildContext context) => SelectionArea(
    child: ReadableWidth(
      child: ListView.builder(
        // Starts at the latest message and stays there as more arrive.
        reverse: true,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.lg,
        ),
        itemCount: messages.length,
        itemBuilder: (context, reversed) {
          final index = messages.length - 1 - reversed;
          final message = messages[index];
          final previous = index == 0 ? null : messages[index - 1];
          final date = message.createdAt?.toLocal();
          final previousDate = previous?.createdAt?.toLocal();
          final isNewDay =
              date != null && !DateUtils.isSameDay(date, previousDate);
          final startsTurn =
              isNewDay ||
              previous?.author?.id != message.author?.id ||
              (date != null &&
                  previousDate != null &&
                  date.difference(previousDate) > _sameTurn);
          return Column(
            key: ValueKey(message.id),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isNewDay) _DayDivider(date),
              _MessageBubble(
                message,
                isMine: message.author?.id == userId,
                startsTurn: startsTurn,
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _DayDivider extends StatelessWidget {
  const _DayDivider(this.day);

  final DateTime day;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
    child: Text(
      intl.DateFormat.yMMMEd(context.l10n.localeName).format(day),
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.labelSmall,
    ),
  );
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble(
    this.message, {
    required this.isMine,
    required this.startsTurn,
  });

  final Message message;
  final bool isMine;
  final bool startsTurn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final date = message.createdAt?.toLocal();
    final author = message.author;
    final hasReactions = context
        .select<InteractionsCubit, Votes>(
          (cubit) => cubit.state.votesOf(message.id, message.votes),
        )
        .tally(null)
        .isNotEmpty;
    void react() => unawaited(
      showReactionPicker(
        context,
        kind: DocumentKind.message,
        id: message.id,
        votes: message.votes,
      ),
    );
    return Column(
      crossAxisAlignment: isMine
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        if (startsTurn)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: Text(
              [
                if (!isMine && author != null) author.displayName,
                if (date != null)
                  intl.DateFormat.jm(context.l10n.localeName).format(date),
              ].join('  ·  '),
              style: theme.textTheme.labelSmall,
            ),
          ),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.84,
          ),
          child: Semantics(
            customSemanticsActions: {
              CustomSemanticsAction(label: context.l10n.react): react,
            },
            child: GestureDetector(
              onDoubleTap: react,
              child: Container(
                margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: isMine
                      ? colors.primaryContainer
                      : colors.surfaceContainer,
                  borderRadius: BorderRadius.circular(AppSpacing.lg),
                ),
                // As wide as what is said, not as wide as allowed.
                child: IntrinsicWidth(child: ContentView(message.html)),
              ),
            ),
          ),
        ),
        if (hasReactions)
          ReactionBar(
            kind: DocumentKind.message,
            id: message.id,
            votes: message.votes,
            canAdd: false,
          ),
      ],
    );
  }
}

class _MessageField extends StatelessWidget {
  const _MessageField({
    required this.controller,
    required this.isSending,
    required this.isEnabled,
    required this.error,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool isSending;
  final bool isEnabled;

  /// Shown with the text it is about, which a message over the page would
  /// cover.
  final ApiException? error;
  final VoidCallback? onSend;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: ReadableWidth(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.xs,
          AppSpacing.sm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                readOnly: !isEnabled,
                minLines: 1,
                maxLines: 6,
                inputFormatters: const [MarkdownContinuation()],
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: context.l10n.messageHint,
                  errorText: error?.localizedMessage(context.l10n),
                  errorMaxLines: 3,
                  isDense: true,
                ),
              ),
            ),
            ValueListenableBuilder(
              valueListenable: controller,
              builder: (context, value, _) => IconButton(
                tooltip: context.l10n.send,
                icon: isSending
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send_rounded),
                color: Theme.of(context).colorScheme.primary,
                onPressed: isSending || value.text.trim().isEmpty
                    ? null
                    : onSend,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
