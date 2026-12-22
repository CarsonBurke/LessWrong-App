import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Makes Back let go of the text selected in [child] before it leaves the
/// page. Goes within a `SelectionArea`.
class BackClearsSelection extends StatefulWidget {
  const BackClearsSelection({required this.child, super.key});

  final Widget child;

  /// Whether Back will clear a selection on the page of [context]. All of a
  /// page's scopes hear of the same Back, and others should then leave it.
  static bool isPending(BuildContext context) {
    final selecting = _BackClearsSelectionState._selecting;
    return selecting != null &&
        ModalRoute.of(selecting.context) == ModalRoute.of(context);
  }

  @override
  State<BackClearsSelection> createState() => _BackClearsSelectionState();
}

class _BackClearsSelectionState extends State<BackClearsSelection> {
  /// Where text is selected. There is one such place at most, as a selection
  /// goes when it loses the focus.
  static _BackClearsSelectionState? _selecting;

  final _notifier = SelectionListenerNotifier();
  bool _hasSelection = false;

  @override
  void initState() {
    super.initState();
    _notifier.addListener(_onSelection);
  }

  @override
  void dispose() {
    if (_selecting == this) _selecting = null;
    _notifier.dispose();
    super.dispose();
  }

  void _onSelection() {
    // Selected text that scrolls in or out of existence reports it mid-frame.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _update());
    } else {
      _update();
    }
  }

  void _update() {
    if (!mounted || !_notifier.registered) return;
    final hasSelection =
        _notifier.selection.status == SelectionStatus.uncollapsed;
    if (hasSelection == _hasSelection) return;
    setState(() => _hasSelection = hasSelection);
    if (hasSelection) {
      _selecting = this;
    } else if (_selecting == this) {
      _selecting = null;
    }
  }

  void _clear() => context.findAncestorStateOfType<SelectableRegionState>()
    ?..hideToolbar()
    ..clearSelection();

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_hasSelection,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _hasSelection) _clear();
    },
    child: SelectionListener(
      selectionNotifier: _notifier,
      child: widget.child,
    ),
  );
}
