import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/topics/widgets/topic_picker.dart';
import 'package:lesswrong_app/voting/voting.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Lets the user judge how well a post's topics fit, and add what is missing.
Future<void> showPostTopics(
  BuildContext context,
  String postId, {
  required VoidCallback onAdded,
}) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => ResourceProvider<List<PostTag>>(
    watch: () => Stream.fromFuture(
      getIt<TagsRepository>().fetchOnPost(postId),
    ).map(Snapshot.new),
    child: _PostTopics(postId, onAdded: onAdded),
  ),
);

class _PostTopics extends StatefulWidget {
  const _PostTopics(this.postId, {required this.onAdded});

  final String postId;
  final VoidCallback onAdded;

  @override
  State<_PostTopics> createState() => _PostTopicsState();
}

class _PostTopicsState extends State<_PostTopics> {
  bool _isAdding = false;
  ApiException? _error;

  Future<void> _add() async {
    if (context.requireAccount() == null) return;
    final topics = context.read<ResourceCubit<List<PostTag>>>();
    final interactions = context.read<InteractionsCubit>();
    final tag = await showTopicPicker(context);
    if (tag == null || !mounted) return;
    setState(() {
      _isAdding = true;
      _error = null;
    });
    try {
      final added = await getIt<TagsRepository>().addToPost(
        tag.id,
        postId: widget.postId,
      );
      if (!mounted) return;
      // Adding it was a vote too, which replaces any the user took back.
      interactions.forgetVotes(added.id);
      topics.update(
        (topics) => [
          for (final topic in topics)
            if (topic.id != added.id) topic,
          added,
        ],
      );
      widget.onAdded();
      setState(() => _isAdding = false);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _isAdding = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final state = context.watch<ResourceCubit<List<PostTag>>>().state;
    final topics = state.data;
    final error = _error ?? state.error;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(l10n.exploreTopics, isAtTop: true),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Text(
                l10n.topicsJudgeHint,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            if (topics == null && state.isLoading)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Center(child: BrandedProgressIndicator()),
              ),
            for (final topic in topics ?? const <PostTag>[])
              ListTile(
                title: Text(topic.tag.name),
                trailing: topic.canVote
                    ? VoteControl(
                        kind: DocumentKind.tagRel,
                        id: topic.id,
                        votes: topic.votes,
                      )
                    : Text('${topic.votes.score}'),
                onTap: () {
                  Navigator.pop(context);
                  unawaited(context.push(topic.tag.location));
                },
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.sm,
                ),
                child: Text(
                  error.localizedMessage(l10n),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ListTile(
              leading: const Icon(Icons.add_rounded),
              title: Text(l10n.topicAdd),
              enabled: !_isAdding && topics != null,
              onTap: _add,
            ),
          ],
        ),
      ),
    );
  }
}
