import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';

void main() {
  late AppLocalizations l10n;
  late String here;

  /// An event at six in the evening, at a place whose clocks are [ahead] of
  /// those of this device.
  EventInfo event({
    Duration ahead = Duration.zero,
    bool isOnline = false,
    bool isPlaceKnown = true,
  }) {
    final start = DateTime(2026, 7, 4, 18);
    final end = start.add(const Duration(hours: 3));
    // By the clocks there, written as though in UTC.
    String there(DateTime time) =>
        '${time.toIso8601String().split('.').first}.000Z';
    return EventInfo.fromJson({
      'startTime': start.subtract(ahead).toUtc().toIso8601String(),
      'endTime': end.subtract(ahead).toUtc().toIso8601String(),
      if (isPlaceKnown) ...{
        'localStartTime': there(start),
        'localEndTime': there(end),
      },
      'onlineEvent': isOnline,
    });
  }

  String plain(String? text) => (text ?? '').replaceAll('\u202f', ' ');

  setUp(() async {
    await initializeDateFormatting();
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
    here = DateTime(2026, 7, 4, 18).timeZoneName;
  });

  test('is by the clocks at the event', () {
    final far = event(ahead: const Duration(hours: 5));
    expect(plain(l10n.eventStart(far)), 'Sat, Jul 4 6:00 PM');
    expect(plain(l10n.eventHours(far)), '6:00 PM – 9:00 PM');
    expect(plain(l10n.eventStartHere(far)), '1:00 PM where you are');
  });

  test('names the day if it is another one here', () {
    final far = event(ahead: const Duration(hours: 20));
    expect(plain(l10n.eventStartHere(far)), 'Jul 3 10:00 PM where you are');
  });

  test('is said once where the clocks agree', () {
    expect(l10n.eventStartHere(event()), isNull);
  });

  test('names the time zone when it is by the clock of the reader', () {
    const ahead = Duration(hours: 5);
    for (final event in [
      event(ahead: ahead, isOnline: true),
      event(ahead: ahead, isPlaceKnown: false),
    ]) {
      expect(plain(l10n.eventStart(event)), 'Sat, Jul 4 1:00 PM $here');
      expect(plain(l10n.eventHours(event)), '1:00 PM – 4:00 PM $here');
      expect(l10n.eventStartHere(event), isNull);
    }
  });
}
