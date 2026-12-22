import 'package:intl/intl.dart' as intl;
import 'package:lesswrong_app/l10n/gen/app_localizations.dart';
import 'package:lesswrong_app/models/post.dart';

/// Says when an event is.
extension EventTime on AppLocalizations {
  /// The day and the hour, for a list.
  String eventStart(EventInfo event) {
    final EventInfo(:start, :isInPlaceTime) = event;
    if (start == null) return '';
    return [
      intl.DateFormat.MMMEd(localeName).add_jm().format(start),
      if (!isInPlaceTime) start.timeZoneName,
    ].join(' ');
  }

  String eventDay(DateTime start) =>
      intl.DateFormat.yMMMMEEEEd(localeName).format(start);

  /// From when until when, on the day that it starts.
  String eventHours(EventInfo event) {
    final EventInfo(:start, :end, :isInPlaceTime) = event;
    if (start == null) return '';
    final hours = [
      _hour(start),
      if (end != null) _hour(end, isNamingDay: !_isSameDay(start, end)),
    ].join(' – ');
    return isInPlaceTime ? hours : '$hours ${start.timeZoneName}';
  }

  /// When it starts by the reader's own clock, if that says something else.
  String? eventStartHere(EventInfo event) {
    final (start, here) = (event.start, event.startTime);
    if (!event.isInPlaceTime || start == null || here == null) return null;
    final isSameDay = _isSameDay(start, here);
    if (isSameDay && start.hour == here.hour && start.minute == here.minute) {
      return null;
    }
    return eventYourTime(_hour(here, isNamingDay: !isSameDay));
  }

  String _hour(DateTime time, {bool isNamingDay = false}) =>
      (isNamingDay
              ? intl.DateFormat.MMMd(localeName).add_jm()
              : intl.DateFormat.jm(localeName))
          .format(time);

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
