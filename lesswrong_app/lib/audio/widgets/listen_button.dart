import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/audio/cubit/listening_cubit.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:material_ui/material_ui.dart';

/// Starts reading a post aloud, or pauses it.
class ListenButton extends StatelessWidget {
  const ListenButton(this.detail, {this.sequenceId, super.key});

  final PostDetail detail;
  final String? sequenceId;

  /// How fast a voice reads. Silent reading is a good deal faster.
  static const _wordsPerMinute = 165;

  int get _minutes {
    final post = detail.post;
    return post.narration?.duration.inMinutes ??
        (post.wordCount ?? 0) ~/ _wordsPerMinute;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (isThis, isPlaying) = context.select<ListeningCubit, (bool, bool)>(
      (cubit) => (
        cubit.state.isAbout(detail.post.id),
        cubit.state.voice.isPlaying,
      ),
    );
    final minutes = _minutes;
    return FilledButton.tonalIcon(
      style: const ButtonStyle(visualDensity: VisualDensity.compact),
      icon: Icon(
        isThis && isPlaying ? Icons.pause_rounded : Icons.headphones_rounded,
        size: 20,
      ),
      label: Text(
        isThis
            ? (isPlaying ? l10n.listenPause : l10n.listenResume)
            : minutes == 0
            ? l10n.listen
            : '${l10n.listen}  ·  ${l10n.postMinutes(minutes)}',
      ),
      onPressed: () {
        final listening = context.read<ListeningCubit>();
        unawaited(
          isThis
              ? listening.toggle()
              : listening.start(detail, sequenceId: sequenceId),
        );
      },
    );
  }
}
