import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// Selectable content whose menu offers, besides copying, what one does with a
/// passage on LessWrong: quote it, react to
/// it, or listen on from it.
class SelectionActions extends StatefulWidget {
  const SelectionActions({
    required this.child,
    this.onQuote,
    this.onReact,
    this.onListen,
    super.key,
  });

  final Widget child;
  final ValueChanged<String>? onQuote;
  final ValueChanged<String>? onReact;

  /// Reads aloud from the passage on.
  final ValueChanged<String>? onListen;

  @override
  State<SelectionActions> createState() => _SelectionActionsState();
}

class _SelectionActionsState extends State<SelectionActions> {
  final GlobalKey<SelectionAreaState> _area = GlobalKey();
  String _selected = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The menu floats above all pages, including one that opens on top.
    if (!(ModalRoute.isCurrentOf(context) ?? true)) {
      _area.currentState?.selectableRegion.hideToolbar();
    }
  }

  /// Where the menu goes.
  ///
  /// [SelectableRegionState.contextMenuAnchors] would do, but fails once one
  /// end of the selection has scrolled so far away that it is no longer built.
  TextSelectionToolbarAnchors _anchors(SelectableRegionState region) {
    final style = ContentTheme.of(context).body;
    final lineHeight = MediaQuery.textScalerOf(context).scale(
      style.fontSize! * (style.height ?? 1),
    );
    return TextSelectionToolbarAnchors.fromSelection(
      renderBox: region.context.findRenderObject()! as RenderBox,
      startGlyphHeight: lineHeight,
      endGlyphHeight: lineHeight,
      selectionEndpoints: region.selectionEndpoints,
    );
  }

  @override
  Widget build(BuildContext context) => SelectionArea(
    key: _area,
    onSelectionChanged: (content) =>
        _selected = content?.plainText.trim() ?? '',
    contextMenuBuilder: (context, region) {
      final l10n = context.l10n;
      ContextMenuButtonItem item(String label, ValueChanged<String> action) =>
          ContextMenuButtonItem(
            label: label,
            onPressed: () {
              final text = _selected;
              region
                ..hideToolbar()
                ..clearSelection();
              if (text.isNotEmpty) action(text);
            },
          );
      return AdaptiveTextSelectionToolbar.buttonItems(
        anchors: _anchors(region),
        buttonItems: [
          if (widget.onQuote case final onQuote?) item(l10n.quote, onQuote),
          if (widget.onReact case final onReact?) item(l10n.react, onReact),
          ...region.contextMenuButtonItems.where(
            (button) => button.type != ContextMenuButtonType.share,
          ),
          if (widget.onListen case final onListen?)
            item(l10n.listenFromHere, onListen),
          item(
            l10n.share,
            (text) => SharePlus.instance.share(ShareParams(text: text)),
          ),
        ],
      );
    },
    child: widget.child,
  );
}
