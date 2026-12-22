import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/app/view/tab_reselection.dart';
import 'package:lesswrong_app/auth/cubit/auth_cubit.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/library/cubit/saved_posts_cubit.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// The user's own corner: what they wrote, kept and read, and how the app
/// behaves.
class YouPage extends StatefulWidget {
  const YouPage({super.key});

  @override
  State<YouPage> createState() => _YouPageState();
}

class _YouPageState extends State<YouPage> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _signOut() async {
    final l10n = context.l10n;
    final isSure = await confirm(
      context,
      title: l10n.signOutTitle,
      message: l10n.signOutMessage,
      action: l10n.signOut,
    );
    if (isSure && mounted) await context.read<AuthCubit>().signOut();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final user = context.watch<AuthCubit>().state.user;
    final savedCount = context.select<SavedPostsCubit, int>(
      (cubit) => cubit.state.posts.length,
    );
    return Scaffold(
      appBar: AppBar(title: Text(l10n.tabYou)),
      floatingActionButton: user == null
          ? null
          : FloatingActionButton.extended(
              heroTag: null,
              icon: const Icon(Icons.edit_rounded),
              label: Text(l10n.writePost),
              onPressed: () => context.push('/compose/post'),
            ),
      body: ScrollsToTopOnReselect(
        controller: _scroll,
        child: ReadableWidth(
          child: ListView(
            controller: _scroll,
            // Room for the button.
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              if (user == null) const _SignInCard() else _AccountCard(user),
              const SizedBox(height: AppSpacing.sm),
              if (user != null) ...[
                _Destination(
                  Icons.edit_note_rounded,
                  l10n.drafts,
                  '/drafts',
                ),
                _Destination(
                  Icons.bookmark_border_rounded,
                  l10n.bookmarks,
                  '/bookmarks',
                ),
              ],
              _Destination(
                Icons.download_for_offline_outlined,
                l10n.saved,
                '/saved',
                detail: savedCount == 0 ? null : '$savedCount',
              ),
              _Destination(Icons.history_rounded, l10n.history, '/history'),
              const Divider(
                indent: AppSpacing.lg,
                endIndent: AppSpacing.lg,
                height: AppSpacing.xl,
              ),
              _Destination(
                Icons.settings_outlined,
                l10n.settings,
                '/settings',
              ),
              if (user != null)
                ListTile(
                  leading: const Icon(Icons.logout_rounded),
                  title: Text(l10n.signOut),
                  onTap: () => unawaited(_signOut()),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Destination extends StatelessWidget {
  const _Destination(this.icon, this.label, this.location, {this.detail});

  final IconData icon;
  final String label;
  final String location;
  final String? detail;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(label),
    trailing: detail == null
        ? null
        : Text(detail!, style: Theme.of(context).textTheme.bodySmall),
    onTap: () => context.push(location),
  );
}

class _AccountCard extends StatelessWidget {
  const _AccountCard(this.user);

  final CurrentUser user;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Card(
        child: ListTile(
          contentPadding: const EdgeInsets.all(AppSpacing.lg),
          leading: InitialAvatar(user.displayName, radius: 26),
          title: Text(user.displayName, style: theme.textTheme.titleLarge),
          subtitle: Text(context.l10n.postKarma(user.karma)),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => context.push(user.brief.location),
        ),
      ),
    );
  }
}

class _SignInCard extends StatelessWidget {
  const _SignInCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.youSignedOutTitle, style: theme.textTheme.titleLarge),
              const SizedBox(height: AppSpacing.sm),
              Text(
                l10n.youSignedOutMessage,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: () => context.push('/sign-in'),
                child: Text(l10n.signIn),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
