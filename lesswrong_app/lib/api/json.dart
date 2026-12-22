import 'package:lesswrong_app/api/api_exception.dart';

/// Small helpers for reading loosely typed API JSON.
///
/// The GraphQL schema types scores and counts as `Float`, so integers can
/// arrive as `12` or `12.0`; these helpers absorb that.
typedef Json = Map<String, dynamic>;

extension JsonReader on Json {
  String? stringOrNull(String key) {
    final value = this[key];
    return value is String && value.isNotEmpty ? value : null;
  }

  String string(String key) => stringOrNull(key) ?? '';

  int? integerOrNull(String key) {
    final value = this[key];
    return value is num && value.isFinite ? value.round() : null;
  }

  int integer(String key) => integerOrNull(key) ?? 0;

  double? doubleOrNull(String key) {
    final value = this[key];
    return value is num ? value.toDouble() : null;
  }

  // `== true` rather than a cast: absent and null both mean false.
  bool boolean(String key) => this[key] == true;

  DateTime? date(String key) {
    final value = this[key];
    return value is String ? DateTime.tryParse(value)?.toLocal() : null;
  }

  Json? object(String key) {
    final value = this[key];
    return value is Map ? value.cast<String, dynamic>() : null;
  }

  /// The object at [key], which the server promised to return.
  Json requiredObject(String key) =>
      object(key) ?? (throw MalformedResponseException('No $key'));

  /// The objects in the list at [key], skipping nulls: LessWrong returns null
  /// entries for documents the viewer may not see.
  List<Json> objects(String key) => jsonObjects(this[key]);

  List<String> strings(String key) {
    final value = this[key];
    return value is List ? value.whereType<String>().toList() : const [];
  }
}

List<Json> jsonObjects(Object? value) => value is List
    ? [
        for (final item in value)
          if (item is Map) item.cast<String, dynamic>(),
      ]
    : const [];
