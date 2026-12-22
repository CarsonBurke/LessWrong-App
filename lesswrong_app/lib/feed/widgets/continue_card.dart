import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// The way back into the post that was left half read.
class ContinueCard extends StatefulWidget {
  const ContinueCard({super.key});

  @override
  State<ContinueCard> createState() => _ContinueCardState();
}

class _ContinueCardState extends State<ContinueCard> {
  /// After this long, a post was abandoned rather than interrupted.
  static const _maxAge = Duration(days: 14);

  final ReadingStore _readings = getIt();
  late final StreamSubscription<void> _changes;
  Reading? _reading;

  /// A post waved away stays away until the app is started again.
  static String? _dismissedId;

  @override
  void initState() {
    super.initState();
    _changes = _readings.changes.listen((_) => unawaited(_load()));
    unawaited(_load());
  }

  Future<void> _load() async {
    final unfinished = await _readings.history(limit: 1, inProgressOnly: true);
    if (!mounted) return;
    final latest = unfinished.firstOrNull;
    final isWorthwhile =
        latest != null &&
        latest.post.id != _dismissedId &&
        DateTime.now().difference(latest.openedAt) < _maxAge;
    final reading = isWorthwhile ? latest : null;
    if (reading != _reading) setState(() => _reading = reading);
  }

  @override
  void dispose() {
    unawaited(_changes.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: const Duration(milliseconds: 200),
    alignment: Alignment.topCenter,
    child: switch (_reading) {
      null => const SizedBox(width: double.infinity),
      final reading => ReadableWidth(
        child: _Card(
          reading,
          onDismiss: () => setState(() {
            _dismissedId = reading.post.id;
            _reading = null;
          }),
        ),
      ),
    },
  );
}

class _Card extends StatelessWidget {
  const _Card(this.reading, {required this.onDismiss});

  final Reading reading;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final post = reading.post;
    final progress = reading.position.fraction;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        0,
      ),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push(post.location),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: AppSpacing.lg),
                child: Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.md,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.continueReading((progress * 100).round()),
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xxs),
                            Text(
                              post.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium,
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.dismiss,
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: onDismiss,
                    ),
                  ],
                ),
              ),
              ExcludeSemantics(
                child: LinearProgressIndicator(value: progress, minHeight: 2.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
