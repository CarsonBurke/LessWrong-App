import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/library/widgets/cover_image.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// A sequence in a list.
class SequenceTile extends StatelessWidget {
  const SequenceTile(this.sequence, {super.key});

  final SequenceBrief sequence;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final author = sequence.author;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xs,
      ),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(AppSpacing.sm),
        child: SizedBox(
          width: 76,
          height: 52,
          child: CoverImage(sequence.gridImageId),
        ),
      ),
      title: Text(
        sequence.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleMedium,
      ),
      subtitle: Text(
        [
          ?author?.displayName,
          if (sequence.postCount > 0) l10n.postCount(sequence.postCount),
        ].join('  ·  '),
      ),
      onTap: () => context.push(sequence.location),
    );
  }
}

/// The parts of a sequence a card shows.
class SequenceCard extends StatelessWidget {
  const SequenceCard(this.sequence, {super.key});

  final SequenceBrief sequence;

  @override
  Widget build(BuildContext context) => CoverCard(
    title: sequence.title,
    subtitle: sequence.author?.displayName ?? '',
    imageId: sequence.gridImageId,
    progress: sequence.postCount == 0
        ? 0
        : sequence.readCount / sequence.postCount,
    onTap: () => context.push(sequence.location),
  );
}
