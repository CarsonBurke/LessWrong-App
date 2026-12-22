import 'package:flutter/services.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lesswrong_app/content/content_highlight.dart';
import 'package:lesswrong_app/content/content_parser.dart';
import 'package:lesswrong_app/content/model/content_document.dart';
import 'package:lesswrong_app/content/widgets/content_image.dart';
import 'package:lesswrong_app/content/widgets/content_scope.dart';
import 'package:lesswrong_app/content/widgets/content_table.dart';
import 'package:lesswrong_app/content/widgets/embed_view.dart';
import 'package:lesswrong_app/content/widgets/flow_text.dart';
import 'package:lesswrong_app/content/widgets/intrinsic_width_hint.dart';
import 'package:lesswrong_app/content/widgets/prediction_view.dart';
import 'package:lesswrong_app/content/widgets/sideways_scroll.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Several blocks with paragraph spacing between them. For short content:
/// long posts give each block to a lazy list instead.
class ContentBlocks extends StatelessWidget {
  const ContentBlocks(this.blocks, {this.keys = const {}, super.key});

  final List<ContentBlock> blocks;

  /// Keys for the blocks at these positions, for finding them on the page.
  final Map<int, Key> keys;

  @override
  Widget build(BuildContext context) {
    final spacing = ContentScope.of(context).theme.blockSpacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, block) in blocks.indexed)
          Padding(
            key: keys[index],
            padding: EdgeInsets.only(
              top: index == 0 ? 0 : spaceBefore(block, spacing),
            ),
            child: ContentBlockView(block),
          ),
      ],
    );
  }
}

/// Headings sit closer to what follows them than to what came before.
double spaceBefore(ContentBlock block, double spacing) => switch (block) {
  HeadingBlock(:final level) => spacing * (level <= 2 ? 2 : 1.6),
  DividerBlock() => spacing * 1.4,
  _ => spacing,
};

/// Draws one block of content.
class ContentBlockView extends StatelessWidget {
  const ContentBlockView(this.block, {super.key});

  final ContentBlock block;

  @override
  Widget build(BuildContext context) {
    final theme = ContentScope.of(context).theme;
    return switch (block) {
      ParagraphBlock(:final flow, :final align) => FlowText(flow, align: align),
      HeadingBlock(:final level, :final flow) => Semantics(
        header: true,
        child: FlowText(flow, style: theme.heading(level)),
      ),
      final ListBlock list => _ListView(list),
      QuoteBlock(:final children) => _Quote(children),
      CodeBlock(:final code) => _Code(code),
      final ImageBlock image => ContentImage(image),
      MathBlock(:final tex) => _DisplayMath(tex),
      final TableBlock table => ContentTable(table),
      DividerBlock() => const _Divider(),
      SpoilerBlock(:final children) => _Spoiler(children),
      final DetailsBlock details => _Details(details),
      final EmbedBlock embed => EmbedView(embed),
      final WidgetBlock widget => WidgetView(widget),
      PredictionBlock(:final questionId) => PredictionView(
        questionId,
        key: ValueKey(questionId),
      ),
      DrawingBlock(:final svg) => _Drawing(svg),
      ModelTextBlock(:final children, :final model) => _ModelText(
        model: model,
        children: children,
      ),
      DialogueBlock(:final speaker, :final children) => _DialogueTurn(
        speaker: speaker,
        children: children,
      ),
      ButtonBlock(:final label, :final href) => Center(
        child: FilledButton(
          onPressed: () => ContentScope.of(context).onLinkTap?.call(href),
          onLongPress: () =>
              ContentScope.of(context).onLinkLongPress?.call(href),
          child: Text(label),
        ),
      ),
    };
  }
}

class _ListView extends StatelessWidget {
  const _ListView(this.list);

  final ListBlock list;

  @override
  Widget build(BuildContext context) {
    final theme = ContentScope.of(context).theme;
    final size = theme.body.fontSize!;
    final last = list.start + list.items.length - 1;
    // Wide enough for the longest number, so the text lines up.
    final markerWidth = list.isOrdered
        ? size * (0.95 + 0.58 * '$last'.length)
        : size * 1.15;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, item) in list.items.indexed)
          Padding(
            padding: EdgeInsets.only(
              top: index == 0 ? 0 : theme.blockSpacing * 0.45,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: MediaQuery.textScalerOf(context).scale(markerWidth),
                  child: Text(
                    list.isOrdered ? '${list.start + index}.' : '•',
                    style: theme.body.copyWith(color: theme.palette.muted),
                  ),
                ),
                Expanded(child: ContentBlocks(item)),
              ],
            ),
          ),
      ],
    );
  }
}

class _Quote extends StatelessWidget {
  const _Quote(this.children);

  final List<ContentBlock> children;

  @override
  Widget build(BuildContext context) {
    final theme = ContentScope.of(context).theme;
    return Container(
      padding: const EdgeInsets.only(left: AppSpacing.lg),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: theme.palette.outline, width: 3),
        ),
      ),
      child: ContentBlocks(children),
    );
  }
}

/// Long lines wrap, as on the site: what authors put in these blocks is as
/// often prose as code. Where the alignment matters, wrapping can be turned
/// off.
class _Code extends StatefulWidget {
  const _Code(this.code);

  final String code;

  @override
  State<_Code> createState() => _CodeState();
}

class _CodeState extends State<_Code> with AutomaticKeepAliveClientMixin {
  /// Shorter lines fit on any phone.
  static const _shortLine = 32;

  bool _isWrapped = true;
  late final bool _hasLongLines = widget.code
      .split('\n')
      .any((line) => line.length > _shortLine);

  @override
  bool get wantKeepAlive => !_isWrapped;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = ContentScope.of(context).theme;
    final l10n = context.l10n;
    const padding = EdgeInsets.fromLTRB(
      AppSpacing.md,
      0,
      AppSpacing.md,
      AppSpacing.md,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.palette.surfaceMid,
        borderRadius: BorderRadius.circular(AppSpacing.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (_hasLongLines)
                IconButton(
                  iconSize: 16,
                  visualDensity: VisualDensity.compact,
                  tooltip: l10n.codeWrap,
                  isSelected: _isWrapped,
                  icon: const Icon(Icons.wrap_text_rounded),
                  onPressed: () {
                    setState(() => _isWrapped = !_isWrapped);
                    updateKeepAlive();
                  },
                ),
              IconButton(
                iconSize: 16,
                visualDensity: VisualDensity.compact,
                tooltip: l10n.copy,
                icon: Icon(Icons.copy_rounded, color: theme.palette.faint),
                onPressed: () =>
                    Clipboard.setData(ClipboardData(text: widget.code)),
              ),
            ],
          ),
          if (_isWrapped)
            Padding(
              padding: padding,
              child: Text(widget.code, style: theme.code),
            )
          else
            SidewaysScroll(
              padding: padding,
              child: Text(widget.code, style: theme.code, softWrap: false),
            ),
        ],
      ),
    );
  }
}

class _DisplayMath extends StatelessWidget {
  const _DisplayMath(this.tex);

  final String tex;

  @override
  Widget build(BuildContext context) {
    final theme = ContentScope.of(context).theme;
    if (tex.isEmpty) {
      return Text(
        '[${context.l10n.mathMissing}]',
        textAlign: TextAlign.center,
        style: theme.body.copyWith(color: theme.palette.muted),
      );
    }
    return IntrinsicWidthHint(
      width: 200,
      child: LayoutBuilder(
        builder: (context, constraints) => SidewaysScroll(
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: Center(
              child: Math.tex(
                tex,
                textStyle: theme.body.copyWith(height: 1),
                textScaleFactor: MediaQuery.textScalerOf(context).scale(1),
                onErrorFallback: (_) => Text(tex, style: theme.code),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Drawing extends StatelessWidget {
  const _Drawing(this.svg);

  final String svg;

  @override
  Widget build(BuildContext context) => Center(
    child: SvgPicture.string(
      svg,
      fit: BoxFit.scaleDown,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    ),
  );
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    final theme = ContentScope.of(context).theme;
    return ExcludeSemantics(
      child: Center(
        child: Text(
          '∗ ∗ ∗',
          style: theme.body.copyWith(color: theme.palette.faint, height: 1.2),
        ),
      ),
    );
  }
}

/// Whether a search within the page has come to something in [blocks], which
/// should then not stay hidden.
bool _isBeingFound(BuildContext context, List<ContentBlock> blocks) {
  final scope = ContentScope.of(context);
  return scope.highlights.any(
        (highlight) => highlight.kind == HighlightKind.activeSearch,
      ) &&
      blocks
          .expand(flowsIn)
          .expand(scope.highlightsFor)
          .any((highlight) => highlight.kind == HighlightKind.activeSearch);
}

class _Spoiler extends StatefulWidget {
  const _Spoiler(this.children);

  final List<ContentBlock> children;

  @override
  State<_Spoiler> createState() => _SpoilerState();
}

class _SpoilerState extends State<_Spoiler> with AutomaticKeepAliveClientMixin {
  bool _isRevealed = false;

  @override
  bool get wantKeepAlive => _isRevealed;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isRevealed || !_isBeingFound(context, widget.children)) return;
    _isRevealed = true;
    updateKeepAlive();
  }

  void _toggle() {
    setState(() => _isRevealed = !_isRevealed);
    updateKeepAlive();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = ContentScope.of(context).theme;
    final content = Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: ContentBlocks(widget.children),
    );
    return Semantics(
      button: true,
      label: _isRevealed ? null : context.l10n.spoilerReveal,
      child: GestureDetector(
        onTap: _toggle,
        child: Container(
          decoration: BoxDecoration(
            color: _isRevealed ? theme.palette.surfaceMid : theme.palette.text,
            borderRadius: BorderRadius.circular(AppSpacing.sm),
          ),
          // The hidden text keeps its space, so revealing it moves nothing,
          // and is kept from selection and screen readers until then.
          child: _isRevealed
              ? content
              : Stack(
                  alignment: Alignment.center,
                  children: [
                    ExcludeSemantics(
                      child: SelectionContainer.disabled(
                        child: IgnorePointer(
                          child: Opacity(opacity: 0, child: content),
                        ),
                      ),
                    ),
                    Text(
                      context.l10n.spoilerReveal,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: theme.palette.surface,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _Details extends StatefulWidget {
  const _Details(this.details);

  final DetailsBlock details;

  @override
  State<_Details> createState() => _DetailsState();
}

class _DetailsState extends State<_Details> with AutomaticKeepAliveClientMixin {
  late bool _isOpen = widget.details.isOpen;

  // Scrolling away should not close what the reader opened.
  @override
  bool get wantKeepAlive => _isOpen != widget.details.isOpen;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isOpen || !_isBeingFound(context, widget.details.children)) return;
    _isOpen = true;
    updateKeepAlive();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = ContentScope.of(context).theme;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: theme.palette.outline),
        borderRadius: BorderRadius.circular(AppSpacing.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _isOpen,
            child: InkWell(
              borderRadius: BorderRadius.circular(AppSpacing.sm),
              onTap: () {
                setState(() => _isOpen = !_isOpen);
                updateKeepAlive();
              },
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedRotation(
                      turns: _isOpen ? 0.25 : 0,
                      duration: const Duration(milliseconds: 160),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        color: theme.palette.muted,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: FlowText(
                        widget.details.title,
                        style: theme.body.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_isOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.md,
              ),
              child: ContentBlocks(widget.details.children),
            ),
        ],
      ),
    );
  }
}

/// Machine-written text, set apart the way the site requires authors to.
class _ModelText extends StatelessWidget {
  const _ModelText({required this.model, required this.children});

  final String model;
  final List<ContentBlock> children;

  @override
  Widget build(BuildContext context) {
    final theme = ContentScope.of(context).theme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.palette.surfaceMid,
        borderRadius: BorderRadius.circular(AppSpacing.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome_outlined,
                size: 14,
                color: theme.palette.muted,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  model.isEmpty ? context.l10n.modelWritten : model,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ContentBlocks(children),
        ],
      ),
    );
  }
}

class _DialogueTurn extends StatelessWidget {
  const _DialogueTurn({required this.speaker, required this.children});

  final String speaker;
  final List<ContentBlock> children;

  @override
  Widget build(BuildContext context) {
    final theme = ContentScope.of(context).theme;
    // A stable colour per speaker makes turns easy to follow.
    final hue = speaker.codeUnits.fold(0, (sum, unit) => sum * 31 + unit) % 360;
    final color = HSLColor.fromAHSL(
      1,
      hue.toDouble(),
      0.4,
      theme.palette.brightness == Brightness.dark ? 0.68 : 0.36,
    ).toColor();
    return Container(
      padding: const EdgeInsets.only(left: AppSpacing.md),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: color, width: 2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            speaker,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(color: color),
          ),
          const SizedBox(height: AppSpacing.xs),
          ContentBlocks(children),
        ],
      ),
    );
  }
}
