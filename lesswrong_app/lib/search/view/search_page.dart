import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/navigation/site_links.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/search/widgets/search_hit_tile.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Searches as you type, across everything or one kind of thing.
class SearchPage extends StatefulWidget {
  const SearchPage({this.initialQuery = '', this.initialIndex, super.key});

  final String initialQuery;
  final SearchIndex? initialIndex;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  /// Long enough to skip most half-typed words, short enough to feel live.
  static const _debounce = Duration(milliseconds: 220);

  late final _text = TextEditingController(text: widget.initialQuery);
  final _scroll = ScrollController();
  final SearchRepository _repository = getIt<SearchRepository>();
  final SearchHistoryStore _history = getIt<SearchHistoryStore>();

  /// Reads the current query and filters each time, so that changing them and
  /// reloading keeps the old results up until the new ones arrive.
  late final PagedCubit<SearchHit> _results =
      PagedCubit.byCursor<SearchHit, int>(
        firstPage: (limit) =>
            Stream.fromFuture(_fetch(0, limit)).map(Snapshot.new),
        nextPage: _fetch,
        idOf: (hit) => (hit.index, hit.id),
        pageSize: 20,
      );

  late String _query = widget.initialQuery.trim();
  late SearchIndex? _index = widget.initialIndex;
  SearchSort _sort = SearchSort.relevance;
  Timer? _timer;
  List<String> _recent = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_loadRecent());
    if (_query.isNotEmpty) unawaited(_results.load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _text.dispose();
    _scroll.dispose();
    unawaited(_results.close());
    super.dispose();
  }

  Future<ListPage<SearchHit>> _fetch(int page, int limit) async {
    final results = await _repository.search(
      _query,
      index: _index,
      sort: _sort,
      page: page,
      perPage: limit,
    );
    // Hits of a kind the app does not know are left out of a page, so only the
    // total says whether there is another.
    return ListPage(
      results.hits,
      next: (page + 1) * limit < results.total ? page + 1 : null,
    );
  }

  Future<void> _loadRecent() async {
    final recent = await _history.recent();
    if (mounted) setState(() => _recent = recent);
  }

  void _onTyped(String text) {
    _timer?.cancel();
    if (text.trim() == _query) return;
    // Emptying the field goes back to recent searches at once.
    if (text.trim().isEmpty) {
      setState(() => _query = '');
    } else {
      _timer = Timer(_debounce, () => _search(text));
    }
  }

  void _search(String text) {
    _timer?.cancel();
    final query = text.trim();
    if (query.isEmpty) return;
    setState(() => _query = query);
    _reload();
  }

  void _reload() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    unawaited(_results.load(isDifferent: true));
  }

  void _searchAgain(String query) {
    _text.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
    FocusScope.of(context).unfocus();
    _search(query);
  }

  /// A search is worth remembering once it has led somewhere.
  Future<void> _remember() async {
    await _history.add(_query);
    await _loadRecent();
  }

  Future<void> _forget(String query) async {
    await _history.remove(query);
    await _loadRecent();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _text,
          autofocus: widget.initialQuery.isEmpty,
          textInputAction: TextInputAction.search,
          autocorrect: false,
          style: Theme.of(context).textTheme.titleMedium,
          decoration: InputDecoration(
            hintText: l10n.searchHint,
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
          ),
          onChanged: _onTyped,
          onSubmitted: _search,
        ),
        actions: [
          ValueListenableBuilder(
            valueListenable: _text,
            builder: (_, value, _) => value.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    tooltip: l10n.searchClear,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _text.clear();
                      _onTyped('');
                    },
                  ),
          ),
        ],
      ),
      body: _query.isEmpty ? _recentSearches(context) : _resultList(context),
    );
  }

  Widget _recentSearches(BuildContext context) {
    final l10n = context.l10n;
    if (_recent.isEmpty) {
      return AppEmptyView(
        icon: Icons.search_rounded,
        title: l10n.searchPrompt,
      );
    }
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        SectionHeader(l10n.searchRecent),
        for (final query in _recent)
          ListTile(
            leading: const Icon(Icons.history_rounded),
            title: Text(query),
            trailing: IconButton(
              tooltip: l10n.remove,
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: () => _forget(query),
            ),
            onTap: () => _searchAgain(query),
          ),
      ],
    );
  }

  Widget _resultList(BuildContext context) {
    final l10n = context.l10n;
    final link = _pastedLocation(_query);
    return BlocProvider.value(
      value: _results,
      child: Column(
        children: [
          _Filters(
            index: _index,
            sort: _sort,
            onIndexChanged: (index) {
              setState(() {
                _index = index;
                if (index == null || index == SearchIndex.tags) {
                  _sort = SearchSort.relevance;
                }
              });
              _reload();
            },
            onSortChanged: (sort) {
              setState(() => _sort = sort);
              _reload();
            },
          ),
          // Always there, so that results do not jump as it comes and goes.
          SizedBox(
            height: 2,
            child: BlocBuilder<PagedCubit<SearchHit>, PagedState<SearchHit>>(
              buildWhen: (a, b) => a.isLoading != b.isLoading,
              builder: (_, state) => state.isLoading
                  ? const LinearProgressIndicator(minHeight: 2)
                  : const SizedBox.shrink(),
            ),
          ),
          if (link != null)
            ListTile(
              leading: const Icon(Icons.link_rounded),
              title: Text(l10n.searchOpenLink),
              subtitle: Text(
                _query,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => openLocation(context, link),
            ),
          Expanded(
            child: PagedView<SearchHit>(
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              emptyIcon: Icons.search_off_rounded,
              emptyTitle: l10n.searchEmptyTitle,
              emptyMessage: l10n.searchEmptySubtitle(_query),
              itemBuilder: (context, hit) => SearchHitTile(
                hit,
                key: ValueKey((hit.index, hit.id)),
                // Among mixed results it needs saying what each one is.
                showKind: _index == null,
                onTap: () {
                  // Or the keyboard would be back along with this page.
                  FocusManager.instance.primaryFocus?.unfocus();
                  unawaited(_remember());
                  unawaited(context.push(hit.location));
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Where a pasted lesswrong.com address leads.
  static String? _pastedLocation(String query) {
    if (!query.startsWith('http')) return null;
    final uri = Uri.tryParse(query);
    return uri == null ? null : SiteLinks.resolve(uri);
  }
}

class _Filters extends StatelessWidget {
  const _Filters({
    required this.index,
    required this.sort,
    required this.onIndexChanged,
    required this.onSortChanged,
  });

  final SearchIndex? index;
  final SearchSort sort;
  final ValueChanged<SearchIndex?> onIndexChanged;
  final ValueChanged<SearchSort> onSortChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Relevance is the only order that makes sense across kinds, and topics
    // have no karma or date.
    final canSort = index != null && index != SearchIndex.tags;
    return Row(
      children: [
        Expanded(
          child: ChoiceBar<SearchIndex?>(
            options: const [null, ...SearchIndex.values],
            selected: index,
            label: (option) => Text(
              option == null
                  ? l10n.searchEverything
                  : searchIndexLabel(l10n, option),
            ),
            onSelected: onIndexChanged,
          ),
        ),
        if (canSort)
          PopupMenuButton<SearchSort>(
            tooltip: l10n.sort,
            icon: Icon(
              Icons.sort_rounded,
              color: sort == SearchSort.relevance
                  ? null
                  : Theme.of(context).colorScheme.primary,
            ),
            initialValue: sort,
            // The keyboard would come back when the menu closes.
            onOpened: () => FocusManager.instance.primaryFocus?.unfocus(),
            onSelected: onSortChanged,
            itemBuilder: (_) => [
              for (final option in SearchSort.values)
                PopupMenuItem(
                  value: option,
                  child: Text(switch (option) {
                    SearchSort.relevance => l10n.sortRelevance,
                    SearchSort.karma => l10n.sortTop,
                    SearchSort.newest => l10n.sortNewest,
                    SearchSort.oldest => l10n.sortOldest,
                  }),
                ),
            ],
          ),
      ],
    );
  }
}
