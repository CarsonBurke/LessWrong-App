import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/feed/widgets/post_tile.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/library/cubit/saved_posts_cubit.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Posts kept on this device, readable without a connection.
class SavedPage extends StatelessWidget {
  const SavedPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<SavedPostsCubit>().state;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.saved),
        bottom: state.saving.isEmpty
            ? null
            : const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(minHeight: 2),
              ),
      ),
      body: state.posts.isEmpty
          ? AppEmptyView(
              icon: Icons.download_for_offline_outlined,
              title: l10n.savedEmpty,
              message: l10n.savedEmptyHint,
            )
          : ReadableWidth(
              child: ListView.separated(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.xxl,
                ),
                itemCount: state.posts.length,
                separatorBuilder: (_, _) => const Divider(
                  indent: AppSpacing.lg,
                  endIndent: AppSpacing.lg,
                ),
                itemBuilder: (_, index) => PostTile(
                  state.posts[index],
                  key: ValueKey(state.posts[index].id),
                ),
              ),
            ),
    );
  }
}
