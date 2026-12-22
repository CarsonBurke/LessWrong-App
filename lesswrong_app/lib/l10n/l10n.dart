import 'package:flutter/widgets.dart';
import 'package:lesswrong_app/l10n/gen/app_localizations.dart';

export 'package:lesswrong_app/l10n/event_time.dart';
export 'package:lesswrong_app/l10n/gen/app_localizations.dart';
export 'package:lesswrong_app/l10n/relative_time.dart';

extension AppLocalizationsX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
