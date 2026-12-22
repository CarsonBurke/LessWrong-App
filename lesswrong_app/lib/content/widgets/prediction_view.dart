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
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// A question within a post that readers answer with a probability.
class PredictionView extends StatelessWidget {
  const PredictionView(this.questionId, {super.key});

  final String questionId;

  @override
  Widget build(BuildContext context) => ResourceProvider(
    watch: () => getIt<PostsRepository>().watchPrediction(questionId),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child:
            BlocBuilder<
              ResourceCubit<PredictionQuestion>,
              ResourceState<PredictionQuestion>
            >(
              builder: (context, state) => switch (state) {
                ResourceState(:final data?) => _Question(questionId, data),
                ResourceState(:final error?) => AppErrorView(
                  error: error,
                  onRetry: context
                      .read<ResourceCubit<PredictionQuestion>>()
                      .load,
                ),
                _ => const SizedBox(
                  height: 160,
                  child: Center(child: BrandedProgressIndicator()),
                ),
              },
            ),
      ),
    ),
  );
}

class _Question extends StatefulWidget {
  const _Question(this.id, this.question);

  final String id;
  final PredictionQuestion question;

  @override
  State<_Question> createState() => _QuestionState();
}

class _QuestionState extends State<_Question>
    with AutomaticKeepAliveClientMixin {
  /// The answer being chosen, until it is sent.
  double? _draft;
  bool _isSending = false;

  // Scrolling past should not lose a half-made choice.
  @override
  bool get wantKeepAlive => _draft != null;

  void _choose(double? percent) {
    setState(() => _draft = percent);
    updateKeepAlive();
  }

  Future<void> _send(int? percent) async {
    if (context.requireAccount() == null) return;
    final cubit = context.read<ResourceCubit<PredictionQuestion>>();
    setState(() => _isSending = true);
    try {
      await getIt<PostsRepository>().predict(widget.id, percent);
      if (mounted) _choose(null);
      if (!cubit.isClosed) await cubit.load();
    } on ApiException catch (error) {
      if (mounted) context.showFailure(error);
    }
    if (mounted) setState(() => _isSending = false);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final question = widget.question;
    final own = question.by(context.watchAccountId());
    final draft = _draft;
    final shown = draft ?? own?.percent ?? 50;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(question.title, style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.md),
        if (question.predictions.isNotEmpty)
          InkWell(
            borderRadius: BorderRadius.circular(AppSpacing.radius),
            onTap: () => unawaited(_showPredictions(context, question)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Histogram(question.histogram),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  l10n.predictionCount(question.predictions.length),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: Slider(
                min: 1,
                max: 99,
                divisions: 98,
                value: shown.clamp(1, 99),
                label: '${shown.round()}%',
                semanticFormatterCallback: (value) => '${value.round()}%',
                onChanged: _isSending ? null : _choose,
              ),
            ),
            Text('${shown.round()}%', style: theme.textTheme.titleMedium),
          ],
        ),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: AppSpacing.sm,
          children: [
            if (own != null && draft == null)
              TextButton(
                onPressed: _isSending ? null : () => _send(null),
                child: Text(l10n.predictionWithdraw),
              ),
            FilledButton(
              onPressed: draft == null || _isSending
                  ? null
                  : () => _send(draft.round()),
              child: Text(
                own == null ? l10n.predictionSubmit : l10n.predictionUpdate,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// How the answers are spread, in steps of ten percent.
class _Histogram extends StatelessWidget {
  const _Histogram(this.counts);

  final List<int> counts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final most = counts.reduce((a, b) => a > b ? a : b);
    return ExcludeSemantics(
      child: Column(
        children: [
          SizedBox(
            height: 72,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final count in counts)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: FractionallySizedBox(
                        alignment: Alignment.bottomCenter,
                        heightFactor: most == 0
                            ? 0.02
                            : (count / most).clamp(0.02, 1),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withValues(
                              alpha: count == 0 ? 0.25 : 0.8,
                            ),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(3),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final label in const ['0%', '50%', '100%'])
                Text(label, style: theme.textTheme.labelSmall),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> _showPredictions(
  BuildContext context,
  PredictionQuestion question,
) {
  final sorted = [...question.predictions]
    ..sort((a, b) => b.percent.compareTo(a.percent));
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      builder: (_, controller) => ListView.builder(
        controller: controller,
        itemCount: sorted.length,
        itemBuilder: (_, index) {
          final prediction = sorted[index];
          final slug = prediction.userSlug;
          return ListTile(
            leading: InitialAvatar(prediction.name),
            title: Text(prediction.name),
            trailing: Text('${prediction.percent.round()}%'),
            onTap: slug == null
                ? null
                : () {
                    Navigator.pop(sheet);
                    unawaited(
                      context.push(
                        Uri(pathSegments: ['', 'users', slug]).toString(),
                      ),
                    );
                  },
          );
        },
      ),
    ),
  );
}
