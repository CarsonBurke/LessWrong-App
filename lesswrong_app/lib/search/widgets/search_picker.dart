import 'dart:async';

import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Picks one thing from an [index] of the site's search.
Future<SearchHit?> showSearchPicker(
  BuildContext context, {
  required SearchIndex index,
  required String hint,
  required Widget Function(SearchHit hit) leading,
  required String Function(SearchHit hit) detail,
}) => showModalBottomSheet<SearchHit>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _SearchPicker(
    index: index,
    hint: hint,
    leading: leading,
    detail: detail,
  ),
);

class _SearchPicker extends StatefulWidget {
  const _SearchPicker({
    required this.index,
    required this.hint,
    required this.leading,
    required this.detail,
  });

  final SearchIndex index;
  final String hint;
  final Widget Function(SearchHit hit) leading;
  final String Function(SearchHit hit) detail;

  @override
  State<_SearchPicker> createState() => _SearchPickerState();
}

class _SearchPickerState extends State<_SearchPicker> {
  Timer? _timer;
  List<SearchHit> _hits = const [];
  ApiException? _error;
  String _query = '';

  /// What [_hits] are for.
  String _answered = '';

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _onTyped(String text) {
    _query = text.trim();
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 220), _search);
  }

  Future<void> _search() async {
    final query = _query;
    if (query.isEmpty) {
      return setState(() {
        _hits = const [];
        _answered = '';
      });
    }
    try {
      final results = await getIt<SearchRepository>().search(
        query,
        index: widget.index,
      );
      if (!mounted || query != _query) return;
      setState(() {
        _hits = results.hits;
        _answered = query;
        _error = null;
      });
    } on ApiException catch (error) {
      if (mounted && query == _query) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: TextField(
              autofocus: true,
              autocorrect: false,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: widget.hint,
                prefixIcon: const Icon(Icons.search_rounded),
              ),
              onChanged: _onTyped,
            ),
          ),
          if (error != null) StaleNotice(error: error, onRetry: _search),
          Expanded(
            child: _hits.isEmpty && _answered.isNotEmpty
                ? AppEmptyView(
                    icon: Icons.search_off_rounded,
                    title: context.l10n.searchEmptyTitle,
                    message: context.l10n.searchEmptySubtitle(_answered),
                  )
                : ListView.builder(
                    itemCount: _hits.length,
                    itemBuilder: (context, index) {
                      final hit = _hits[index];
                      return ListTile(
                        leading: widget.leading(hit),
                        title: Text(hit.title),
                        subtitle: Text(widget.detail(hit)),
                        onTap: () => Navigator.pop(context, hit),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
