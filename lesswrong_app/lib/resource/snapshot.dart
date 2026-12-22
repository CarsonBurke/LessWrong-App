import 'package:equatable/equatable.dart';

/// A value together with where it came from.
class Snapshot<T> extends Equatable {
  const Snapshot(this.data, {this.cachedAt});

  final T data;

  /// When the value was stored, if it came from the device's cache. `null`
  /// means it has just arrived from the server.
  final DateTime? cachedAt;

  bool get isFresh => cachedAt == null;

  Snapshot<R> map<R>(R Function(T data) convert) =>
      Snapshot(convert(data), cachedAt: cachedAt);

  @override
  List<Object?> get props => [data, cachedAt];
}

extension SnapshotStream<T> on Stream<Snapshot<T>> {
  Stream<Snapshot<R>> mapData<R>(R Function(T data) convert) =>
      map((snapshot) => snapshot.map(convert));
}
