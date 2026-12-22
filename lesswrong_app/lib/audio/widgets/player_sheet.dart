import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/audio/cubit/listening_cubit.dart';
import 'package:lesswrong_app/audio/media_session.dart';
import 'package:lesswrong_app/audio/widgets/listening_dock.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// The full controls for listening.
Future<void> showPlayerSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => const _PlayerSheet(),
    );

class _PlayerSheet extends StatelessWidget {
  const _PlayerSheet();

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<ListeningCubit, ListeningState>(
        listenWhen: (previous, current) => current.detail == null,
        listener: (context, _) => Navigator.pop(context),
        builder: (context, state) => state.detail == null
            ? const SizedBox.shrink()
            : SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    0,
                    AppSpacing.xl,
                    AppSpacing.lg,
                  ),
                  child: _Controls(state),
                ),
              ),
      );
}

class _Controls extends StatelessWidget {
  const _Controls(this.state);

  final ListeningState state;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final listening = context.read<ListeningCubit>();
    final post = state.post!;
    final voice = state.voice;
    final sentence = voice.sentence;
    final hasNext = state.sequenceId != null && state.detail!.next != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () {
            final location = state.sequenceId == null
                ? post.location
                : '/s/${state.sequenceId}/p/${post.id}';
            final navigator = Navigator.of(context);
            final page = navigator.context;
            navigator.pop();
            unawaited(openLocation(page, location));
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                post.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge,
              ),
              if (post.author case final author?)
                Text(author.displayName, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (sentence != null)
          // Of fixed height, so that the controls stay under the thumb.
          SizedBox(
            height: MediaQuery.textScalerOf(context).heightOf(
              ContentTheme.of(context).small.body,
              lines: 4,
            ),
            child: Align(
              alignment: Alignment.topLeft,
              child: Text(
                sentence.text,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: ContentTheme.of(context).small.body,
              ),
            ),
          ),
        _SeekBar(
          position: voice.position,
          duration: voice.duration,
          onSeek: listening.seek,
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (hasNext) const SizedBox(width: AppSpacing.minTouchTarget),
            _SkipButton(
              icon: Icons.replay_rounded,
              amount: -MediaSession.skipBack,
              label: l10n.listenBack(MediaSession.skipBack.inSeconds),
            ),
            const SizedBox(width: AppSpacing.lg),
            PlayButton(
              isPlaying: voice.isPlaying,
              isLoading: voice.isLoading,
              size: 52,
              onPressed: () => unawaited(listening.toggle()),
            ),
            const SizedBox(width: AppSpacing.lg),
            _SkipButton(
              icon: Icons.forward_30_rounded,
              amount: MediaSession.skipForward,
              label: l10n.listenForward(MediaSession.skipForward.inSeconds),
            ),
            if (hasNext)
              IconButton(
                tooltip: l10n.listenNext,
                icon: const Icon(Icons.skip_next_rounded),
                onPressed: () => unawaited(listening.playNext()),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _Speeds(selected: state.speed, onSelected: listening.setSpeed),
        const Divider(height: AppSpacing.xl),
        _VoiceTile(state),
        _SleepTile(timer: state.sleepTimer, onChanged: listening.setSleepTimer),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.stop_rounded),
          title: Text(l10n.listenStop),
          onTap: () => unawaited(listening.dismiss()),
        ),
      ],
    );
  }
}

class _SkipButton extends StatelessWidget {
  const _SkipButton({
    required this.icon,
    required this.amount,
    required this.label,
  });

  final IconData icon;
  final Duration amount;
  final String label;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    iconSize: 32,
    icon: amount.isNegative
        // There is no icon for fifteen seconds.
        ? Stack(
            alignment: Alignment.center,
            children: [
              Icon(icon),
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  '${amount.inSeconds.abs()}',
                  textScaler: TextScaler.noScaling,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          )
        : Icon(icon),
    onPressed: () => unawaited(context.read<ListeningCubit>().skip(amount)),
  );
}

class _SeekBar extends StatefulWidget {
  const _SeekBar({
    required this.position,
    required this.duration,
    required this.onSeek,
  });

  final Duration position;
  final Duration duration;
  final ValueChanged<Duration> onSeek;

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  /// Where the thumb is held, while it is.
  double? _held;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall;
    final total = widget.duration.inMilliseconds;
    final value = total == 0
        ? 0.0
        : (widget.position.inMilliseconds / total).clamp(0.0, 1.0);
    final shown = _held ?? value;
    final position = widget.duration * shown;
    return Column(
      children: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
          ),
          child: Slider(
            value: shown,
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            semanticFormatterCallback: (value) =>
                formatPlayTime(widget.duration * value),
            onChanged: total == 0
                ? null
                : (value) => setState(() => _held = value),
            onChangeEnd: (value) {
              widget.onSeek(widget.duration * value);
              setState(() => _held = null);
            },
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(formatPlayTime(position), style: style),
            Text(
              '-${formatPlayTime(widget.duration - position)}',
              style: style,
            ),
          ],
        ),
      ],
    );
  }
}

class _Speeds extends StatelessWidget {
  const _Speeds({required this.selected, required this.onSelected});

  final double selected;
  final ValueChanged<double> onSelected;

  @override
  Widget build(BuildContext context) => ChoiceBar(
    padding: EdgeInsets.zero,
    showCheckmark: false,
    options: ListeningCubit.speeds,
    selected: selected,
    label: (speed) => Text(formatSpeed(speed)),
    onSelected: onSelected,
  );
}

/// `1×` or `1.25×`.
String formatSpeed(double speed) =>
    '${speed == speed.roundToDouble() ? speed.round() : speed}×';

class _VoiceTile extends StatefulWidget {
  const _VoiceTile(this.state);

  final ListeningState state;

  @override
  State<_VoiceTile> createState() => _VoiceTileState();
}

class _VoiceTileState extends State<_VoiceTile> {
  /// Finding out what there is to choose from.
  bool _isLoading = false;

  ListeningState get state => widget.state;

  /// What is reading, which need not be what was asked for.
  String _current(AppLocalizations l10n) => switch (state.source) {
    VoiceSource.recording => l10n.voiceRecording,
    VoiceSource.device => l10n.voiceDevice,
    VoiceSource.narration when state.voiceId == NarrationVoice.authorId =>
      l10n.voiceAuthor,
    VoiceSource.narration =>
      state.voices
              .where((voice) => voice.id == state.voiceId)
              .firstOrNull
              ?.name ??
          '',
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.record_voice_over_outlined),
      title: Text(l10n.voice),
      subtitle: Text(
        [
          _current(l10n),
          if (state.isFallback) l10n.voiceFallback,
        ].join('\n'),
      ),
      trailing: _isLoading
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.chevron_right_rounded),
      onTap: _isLoading ? null : () => unawaited(_choose(context)),
    );
  }

  Future<void> _choose(BuildContext context) async {
    final listening = context.read<ListeningCubit>();
    // Usually known by now, unless the device has done all the reading.
    if (state.voices.isEmpty) {
      setState(() => _isLoading = true);
      await listening.refreshVoices();
      if (!context.mounted) return;
      setState(() => _isLoading = false);
    }
    final l10n = context.l10n;
    final now = listening.state;
    SheetAction option(
      String label,
      String hint,
      VoiceSource source, [
      String? voiceId,
    ]) {
      final isSelected =
          now.source == source &&
          (source != VoiceSource.narration || now.voiceId == voiceId);
      return SheetAction(
        icon: isSelected
            ? Icons.radio_button_checked_rounded
            : Icons.radio_button_off_rounded,
        label: label,
        hint: hint,
        onSelected: () =>
            unawaited(listening.chooseVoice(source, voiceId: voiceId)),
      );
    }

    await showActionSheet(
      context,
      actions: [
        if (now.post?.narration != null)
          option(
            l10n.voiceRecording,
            l10n.voiceRecordingHint,
            VoiceSource.recording,
          ),
        for (final voice in now.voices)
          option(
            voice.name,
            voice.description,
            VoiceSource.narration,
            voice.id,
          ),
        if (now.voices.isNotEmpty)
          option(
            l10n.voiceAuthor,
            l10n.voiceAuthorHint,
            VoiceSource.narration,
            NarrationVoice.authorId,
          ),
        option(l10n.voiceDevice, l10n.voiceDeviceHint, VoiceSource.device),
      ],
    );
  }
}

class _SleepTile extends StatelessWidget {
  const _SleepTile({required this.timer, required this.onChanged});

  static const _minutes = [10, 20, 30, 45, 60];

  final SleepTimer? timer;
  final ValueChanged<SleepTimer?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.bedtime_outlined),
      title: Text(l10n.sleepTimer),
      trailing: Text(
        switch (timer) {
          null => l10n.sleepTimerOff,
          SleepAtEndOfPost() => l10n.sleepTimerEndOfPost,
          SleepAt(:final time) => MaterialLocalizations.of(
            context,
          ).formatTimeOfDay(TimeOfDay.fromDateTime(time)),
        },
      ),
      onTap: () => unawaited(
        showActionSheet(
          context,
          actions: [
            SheetAction(
              icon: Icons.timer_off_outlined,
              label: l10n.sleepTimerOff,
              onSelected: () => onChanged(null),
            ),
            for (final minutes in _minutes)
              SheetAction(
                icon: Icons.timer_outlined,
                label: l10n.postMinutes(minutes),
                onSelected: () => onChanged(
                  SleepAt(DateTime.now().add(Duration(minutes: minutes))),
                ),
              ),
            SheetAction(
              icon: Icons.article_outlined,
              label: l10n.sleepTimerEndOfPost,
              onSelected: () => onChanged(const SleepAtEndOfPost()),
            ),
          ],
        ),
      ),
    );
  }
}
