import 'dart:convert';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/json.dart';
import 'package:lesswrong_app/models/comment_tree.dart';
import 'package:lesswrong_app/repositories/filter_settings.dart';
import 'package:lesswrong_app/theme/reading_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How much of each post a list shows.
enum FeedDensity { comfortable, compact }

/// Everything the user can adjust that belongs to this device rather than to
/// their account.
class AppSettings extends Equatable {
  const AppSettings({
    this.theme = ReadingTheme.system,
    this.reading = const ReadingPreferences(),
    this.density = FeedDensity.comfortable,
    this.commentSort = CommentSort.top,
    this.hideRead = false,
    this.showImages = true,
    this.backgroundNotifications = false,
    this.speechRate = 1,
    this.narrationVoice,
    this.filterSettings = const FilterSettings(),
  });

  factory AppSettings.fromJson(Json json) {
    const defaults = AppSettings();
    T choice<T extends Enum>(String key, List<T> values, T fallback) =>
        values.asNameMap()[json[key]] ?? fallback;
    final reading = json.object('reading') ?? const {};
    return AppSettings(
      theme: choice('theme', ReadingTheme.values, defaults.theme),
      reading: ReadingPreferences(
        font:
            ReadingFont.values.asNameMap()[reading['font']] ??
            defaults.reading.font,
        size: reading.doubleOrNull('size') ?? defaults.reading.size,
        lineHeight:
            reading.doubleOrNull('lineHeight') ?? defaults.reading.lineHeight,
        isJustified: reading.boolean('isJustified'),
      ),
      density: choice('density', FeedDensity.values, defaults.density),
      commentSort: choice(
        'commentSort',
        CommentSort.values,
        defaults.commentSort,
      ),
      hideRead: json.boolean('hideRead'),
      showImages: json['showImages'] != false,
      backgroundNotifications: json.boolean('backgroundNotifications'),
      speechRate: json.doubleOrNull('speechRate') ?? defaults.speechRate,
      narrationVoice: json.stringOrNull('narrationVoice'),
      filterSettings: switch (json.object('filterSettings')) {
        final settings? => FilterSettings.fromJson(settings),
        null => defaults.filterSettings,
      },
    );
  }

  final ReadingTheme theme;
  final ReadingPreferences reading;
  final FeedDensity density;
  final CommentSort commentSort;
  final bool hideRead;
  final bool showImages;
  final bool backgroundNotifications;
  final double speechRate;

  /// See `ListeningState.preferredVoice`.
  final String? narrationVoice;

  /// Topic weights for reading signed out. An account has its own.
  final FilterSettings filterSettings;

  Json toJson() => {
    'theme': theme.name,
    'reading': {
      'font': reading.font.name,
      'size': reading.size,
      'lineHeight': reading.lineHeight,
      'isJustified': reading.isJustified,
    },
    'density': density.name,
    'commentSort': commentSort.name,
    'hideRead': hideRead,
    'showImages': showImages,
    'backgroundNotifications': backgroundNotifications,
    'speechRate': speechRate,
    'narrationVoice': ?narrationVoice,
    'filterSettings': filterSettings.toJson(),
  };

  AppSettings copyWith({
    ReadingTheme? theme,
    ReadingPreferences? reading,
    FeedDensity? density,
    CommentSort? commentSort,
    bool? hideRead,
    bool? showImages,
    bool? backgroundNotifications,
    double? speechRate,
    String? narrationVoice,
    FilterSettings? filterSettings,
  }) => AppSettings(
    theme: theme ?? this.theme,
    reading: reading ?? this.reading,
    density: density ?? this.density,
    commentSort: commentSort ?? this.commentSort,
    hideRead: hideRead ?? this.hideRead,
    showImages: showImages ?? this.showImages,
    backgroundNotifications:
        backgroundNotifications ?? this.backgroundNotifications,
    speechRate: speechRate ?? this.speechRate,
    narrationVoice: narrationVoice ?? this.narrationVoice,
    filterSettings: filterSettings ?? this.filterSettings,
  );

  @override
  List<Object?> get props => [
    theme,
    reading,
    density,
    commentSort,
    hideRead,
    showImages,
    backgroundNotifications,
    speechRate,
    narrationVoice,
    filterSettings,
  ];
}

/// Holds [AppSettings] and writes every change to disk.
class SettingsCubit extends Cubit<AppSettings> {
  SettingsCubit(this._preferences) : super(_load(_preferences));

  static const storageKey = 'settings';

  final SharedPreferences _preferences;

  static AppSettings _load(SharedPreferences preferences) {
    final stored = preferences.getString(storageKey);
    if (stored == null) return const AppSettings();
    try {
      return AppSettings.fromJson(
        (jsonDecode(stored) as Map).cast<String, dynamic>(),
      );
    } on FormatException {
      return const AppSettings();
    }
  }

  void update(AppSettings Function(AppSettings settings) change) =>
      emit(change(state));

  void updateReading(
    ReadingPreferences Function(ReadingPreferences reading) change,
  ) => emit(state.copyWith(reading: change(state.reading)));

  @override
  void onChange(Change<AppSettings> change) {
    super.onChange(change);
    // SharedPreferences updates its memory at once and the disk in order, so
    // nothing is gained by waiting.
    _preferences
        .setString(storageKey, jsonEncode(change.nextState.toJson()))
        .ignore();
  }
}
