import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/library/widgets/sequence_tile.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Every sequence on the site, newest first.
class SequencesPage extends StatelessWidget {
  const SequencesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final library = getIt<LibraryRepository>();
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.exploreSequences)),
      body: PagedProvider(
        create: () => PagedCubit(
          firstPage: (limit) => library.watchCommunitySequences(limit: limit),
          nextPage: (offset, limit) =>
              library.fetchCommunitySequences(offset: offset, limit: limit),
          idOf: (sequence) => sequence.id,
        ),
        child: PagedView<SequenceBrief>(
          hasDividers: false,
          itemBuilder: (_, sequence) => SequenceTile(sequence),
        ),
      ),
    );
  }
}
