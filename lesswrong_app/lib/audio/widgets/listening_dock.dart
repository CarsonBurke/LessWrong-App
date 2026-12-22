import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/audio/cubit/listening_cubit.dart';
import 'package:lesswrong_app/audio/widgets/player_sheet.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Keeps a small player at the bottom of every page while listening.
class ListeningDock extends StatefulWidget {
  const ListeningDock({
    required this.navigatorKey,
    required this.child,
    super.key,
  });

  /// The dock sits outside the navigator, but opens a sheet inside it.
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<ListeningDock> createState() => _ListeningDockState();
}

class _ListeningDockState extends State<ListeningDock> {
  bool _isSheetOpen = false;

  Future<void> _open() async {
    final context = widget.navigatorKey.currentContext;
    if (context == null) return;
    setState(() => _isSheetOpen = true);
    await showPlayerSheet(context);
    if (mounted) setState(() => _isSheetOpen = false);
  }

  @override
  Widget build(BuildContext context) {
    final isListening = context.select<ListeningCubit, bool>(
      (cubit) => cubit.state.detail != null,
    );
    final media = MediaQuery.of(context);
    // Typing needs the room more.
    final isVisible =
        isListening && !_isSheetOpen && media.viewInsets.bottom == 0;
    return Column(
      children: [
        Expanded(
          child: MediaQuery(
            data: isVisible ? media.removePadding(removeBottom: true) : media,
            child: widget.child,
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: isVisible
              ? _MiniPlayer(onOpen: _open)
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// There is no overlay this far out, so buttons here have labels for screen
/// readers but no tooltips.
class _MiniPlayer extends StatelessWidget {
  const _MiniPlayer({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final state = context.watch<ListeningCubit>().state;
    final listening = context.read<ListeningCubit>();
    final voice = state.voice;
    final post = state.post;
    if (post == null) return const SizedBox.shrink();
    final total = voice.duration.inMilliseconds;
    return Material(
      color: colors.surfaceContainerHigh,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: LinearProgressIndicator(
              value: total == 0
                  ? 0
                  : (voice.position.inMilliseconds / total).clamp(0, 1),
              minHeight: 2,
            ),
          ),
          SafeArea(
            top: false,
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: onOpen,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.sm,
                        AppSpacing.sm,
                        AppSpacing.sm,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            post.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall,
                          ),
                          Text(
                            total == 0
                                ? l10n.listenPreparing
                                : l10n.listenRemaining(
                                    formatPlayTime(
                                      (voice.duration - voice.position) *
                                          (1 / state.speed),
                                    ),
                                  ),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                PlayButton(
                  isPlaying: voice.isPlaying,
                  isLoading: voice.isLoading,
                  onPressed: () => unawaited(listening.toggle()),
                ),
                Semantics(
                  label: l10n.listenStop,
                  child: IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => unawaited(listening.dismiss()),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Play or pause, with a ring around it while sound is on its way.
class PlayButton extends StatelessWidget {
  const PlayButton({
    required this.isPlaying,
    required this.isLoading,
    required this.onPressed,
    this.size = 28,
    super.key,
  });

  final bool isPlaying;
  final bool isLoading;
  final VoidCallback onPressed;
  final double size;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      Semantics(
        label: isPlaying ? context.l10n.listenPause : context.l10n.listenResume,
        child: IconButton(
          iconSize: size,
          icon: Icon(
            isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
          ),
          onPressed: onPressed,
        ),
      ),
      if (isLoading && isPlaying)
        IgnorePointer(
          child: SizedBox.square(
            dimension: size + 14,
            child: const CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
    ],
  );
}

/// `4:05`, or `1:04:05` for the long ones.
String formatPlayTime(Duration time) {
  String two(int number) => '$number'.padLeft(2, '0');
  final seconds = two(time.inSeconds.remainder(60));
  final minutes = time.inMinutes.remainder(60);
  return time.inHours > 0
      ? '${time.inHours}:${two(minutes)}:$seconds'
      : '$minutes:$seconds';
}
