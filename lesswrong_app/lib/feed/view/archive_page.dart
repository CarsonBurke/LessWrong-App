import 'package:intl/intl.dart' as intl;
import 'package:lesswrong_app/feed/widgets/feed_sliver.dart';
import 'package:lesswrong_app/feed/widgets/post_tile.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Everything posted on a given day, best first. Swipe to move through time.
class ArchivePage extends StatefulWidget {
  const ArchivePage({super.key});

  @override
  State<ArchivePage> createState() => _ArchivePageState();
}

class _ArchivePageState extends State<ArchivePage> {
  /// Before the site opened, imported posts from Overcoming Bias go back this
  /// far.
  static final _firstDay = DateTime(2006, 11);

  /// Page 0 is today, page 1 yesterday and so on. Starts with yesterday, since
  /// today is empty in the morning, and has few votes to go by after that.
  int _page = 1;
  late final _pages = PageController(initialPage: _page);
  final DateTime _today = DateUtils.dateOnly(DateTime.now());

  /// Counts calendar days; days when the clocks change are not 24 hours long.
  DateTime _dayAt(int page) =>
      DateTime(_today.year, _today.month, _today.day - page);

  int _pageOf(DateTime day) => DateTime.utc(
    _today.year,
    _today.month,
    _today.day,
  ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final day = await showDatePicker(
      context: context,
      firstDate: _firstDay,
      lastDate: _today,
      initialDate: _dayAt(_page),
    );
    if (day != null && mounted) _pages.jumpToPage(_pageOf(day));
  }

  void _step(int by) => _pages.animateToPage(
    _page + by,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOutCubic,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = intl.DateFormat.yMMMEd(l10n.localeName);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.exploreArchive),
        actions: [
          IconButton(
            tooltip: l10n.archivePickDay,
            icon: const Icon(Icons.calendar_month_outlined),
            onPressed: _pickDay,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Row(
            children: [
              IconButton(
                tooltip: l10n.archiveOlder,
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () => _step(1),
              ),
              Expanded(
                child: Text(
                  format.format(_dayAt(_page)),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: l10n.archiveNewer,
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: _page == 0 ? null : () => _step(-1),
              ),
            ],
          ),
        ),
      ),
      body: PageView.builder(
        controller: _pages,
        // Older is to the left, as on a calendar.
        reverse: true,
        itemCount: _pageOf(_firstDay) + 1,
        onPageChanged: (page) => setState(() => _page = page),
        itemBuilder: (_, page) => PagedProvider(
          create: () => pagedFeed(PostFeed.onDay(_dayAt(page)), pageSize: 50),
          child: PagedView<Post>(
            header: const [
              SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xs)),
            ],
            emptyIcon: Icons.event_busy_outlined,
            itemBuilder: (_, post) => PostTile(post, key: ValueKey(post.id)),
          ),
        ),
      ),
    );
  }
}
