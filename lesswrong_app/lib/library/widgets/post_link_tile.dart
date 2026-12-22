import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/feed/post_actions.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/interactions_cubit.dart';
import 'package:material_ui/material_ui.dart';

/// A post as a line in a table of contents.
class PostLinkTile extends StatelessWidget {
  const PostLinkTile(this.post, {this.location, this.indent = 0, super.key});

  final Post post;
  final String? location;
  final double indent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isRead = context.select<InteractionsCubit, bool>(
      (cubit) => cubit.state.isRead(post.id, original: post.isRead),
    );
    final minutes = post.readMinutes ?? 0;
    return ListTile(
      contentPadding: EdgeInsets.only(
        left: AppSpacing.lg + indent,
        right: AppSpacing.lg,
      ),
      minLeadingWidth: 20,
      horizontalTitleGap: AppSpacing.md,
      leading: Icon(
        isRead
            ? Icons.check_circle_rounded
            : Icons.radio_button_unchecked_rounded,
        size: 18,
        color: isRead ? theme.colorScheme.primary : theme.colorScheme.outline,
        semanticLabel: isRead ? context.l10n.postRead : null,
      ),
      title: Text(
        post.title,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w400,
          color: isRead ? theme.colorScheme.onSurfaceVariant : null,
        ),
      ),
      trailing: minutes > 0
          ? Text(
              context.l10n.postMinutes(minutes),
              style: theme.textTheme.labelSmall,
            )
          : null,
      onTap: () => context.push(location ?? post.location, extra: post),
      onLongPress: () => showPostActions(context, post),
    );
  }
}
