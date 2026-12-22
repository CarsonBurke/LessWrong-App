import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/background/notification_poller.dart';
import 'package:lesswrong_app/models/models.dart';

void main() {
  test('announces what is unread and new, oldest first', () {
    AppNotification notification(int day, {bool isRead = false}) =>
        AppNotification(
          id: '$day',
          type: 'newReply',
          createdAt: DateTime(2026, 1, day),
          isRead: isRead,
        );
    final fresh = NotificationPoller.freshNotifications(
      [
        notification(5),
        notification(4, isRead: true),
        notification(3),
        notification(2),
        const AppNotification(id: 'undated', type: 'newReply'),
      ],
      since: DateTime(2026, 1, 2),
    );
    expect(fresh.map((notification) => notification.id), ['3', '5']);
  });
}
