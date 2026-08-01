import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/l10n/l10n.dart';

void main() {
  group('RelativeTime.timeAgo', () {
    late AppLocalizations l10n;
    final now = DateTime.utc(2026, 6, 15, 12);

    setUp(() async {
      l10n = await AppLocalizations.delegate.load(const Locale('en'));
    });

    String ago(Duration difference) =>
        l10n.timeAgo(now.subtract(difference), now: now);

    test('reports very recent timestamps as just now', () {
      expect(ago(const Duration(seconds: 30)), 'just now');
    });

    test('reports a future timestamp as just now rather than negative', () {
      expect(
        l10n.timeAgo(now.add(const Duration(days: 2)), now: now),
        'just now',
      );
    });

    test('uses minutes below an hour', () {
      expect(ago(const Duration(minutes: 1)), '1 minute ago');
      expect(ago(const Duration(minutes: 59)), '59 minutes ago');
    });

    test('uses hours below a day', () {
      expect(ago(const Duration(hours: 1)), '1 hour ago');
      expect(ago(const Duration(hours: 23)), '23 hours ago');
    });

    test('uses days below a month', () {
      expect(ago(const Duration(days: 1)), '1 day ago');
      expect(ago(const Duration(days: 29)), '29 days ago');
    });

    test('uses months below a year', () {
      expect(ago(const Duration(days: 30)), '1 month ago');
      expect(ago(const Duration(days: 364)), '12 months ago');
    });

    test('uses years beyond that', () {
      expect(ago(const Duration(days: 365)), '1 year ago');
      expect(ago(const Duration(days: 800)), '2 years ago');
    });

    test('localizes into Spanish', () async {
      final es = await AppLocalizations.delegate.load(const Locale('es'));
      expect(
        es.timeAgo(now.subtract(const Duration(days: 2)), now: now),
        'hace 2 días',
      );
    });
  });
}
