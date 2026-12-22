import 'package:lesswrong_app/api/json.dart';

/// Where the site sends one kind of notification.
///
/// Accounts hold these in either of two shapes: `{onsite: {...}, email:
/// {...}}`, or an older one with a single `channel`. Writing always uses the
/// first, keeping whatever schedule was set on the site.
class NotificationChannels {
  const NotificationChannels({
    required this.isOnSite,
    required this.isByEmail,
    this._onSite = _defaults,
    this._email = _defaults,
  });

  factory NotificationChannels.parse(Object? setting) {
    if (setting is! Map) {
      return const NotificationChannels(isOnSite: true, isByEmail: false);
    }
    final json = setting.cast<String, dynamic>();
    final onSite = json.object('onsite');
    final email = json.object('email');
    if (onSite != null && email != null) {
      return NotificationChannels(
        isOnSite: onSite.boolean('enabled'),
        isByEmail: email.boolean('enabled'),
        onSite: onSite,
        email: email,
      );
    }
    final channel = json.string('channel');
    final schedule = {
      for (final key in _defaults.keys) key: json[key] ?? _defaults[key],
    };
    return NotificationChannels(
      isOnSite: channel == 'onsite' || channel == 'both',
      isByEmail: channel == 'email' || channel == 'both',
      onSite: schedule,
      email: schedule,
    );
  }

  static const Json _defaults = {
    'batchingFrequency': 'realtime',
    'timeOfDayGMT': 12,
    'dayOfWeekGMT': 'Monday',
  };

  final bool isOnSite;
  final bool isByEmail;
  final Json _onSite;
  final Json _email;

  NotificationChannels copyWith({bool? isOnSite, bool? isByEmail}) =>
      NotificationChannels(
        isOnSite: isOnSite ?? this.isOnSite,
        isByEmail: isByEmail ?? this.isByEmail,
        onSite: _onSite,
        email: _email,
      );

  Json toJson() => {
    'onsite': {..._onSite, 'enabled': isOnSite},
    'email': {..._email, 'enabled': isByEmail},
  };
}
