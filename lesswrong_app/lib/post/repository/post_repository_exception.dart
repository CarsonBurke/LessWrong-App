import 'package:equatable/equatable.dart';

/// Base type for every failure surfaced by
/// [PostRepository](post_repository.dart).
///
/// The repository never lets a raw transport or parsing error escape, so
/// callers can exhaustively `switch` on this sealed hierarchy and decide what
/// to show the user without inspecting error strings.
sealed class PostRepositoryException extends Equatable implements Exception {
  const PostRepositoryException(this.label, this.error, this.stackTrace);

  /// Stable name for this failure, used in logs and equality.
  final String label;

  /// The underlying error that caused this failure.
  final Object error;

  /// The stack trace captured where the failure originated.
  final StackTrace stackTrace;

  @override
  List<Object?> get props => [label, error.toString()];

  @override
  String toString() => '$label($error)';
}

/// The request never produced a response: no connectivity, DNS failure, TLS
/// problem or timeout.
final class NetworkException extends PostRepositoryException {
  const NetworkException(Object error, StackTrace stackTrace)
    : super('NetworkException', error, stackTrace);
}

/// The server responded, but not successfully.
final class ServerException extends PostRepositoryException {
  const ServerException(this.statusCode, Object error, StackTrace stackTrace)
    : super('ServerException', error, stackTrace);

  /// The HTTP status code returned by the server.
  final int statusCode;

  @override
  List<Object?> get props => [...super.props, statusCode];

  @override
  String toString() => 'ServerException($statusCode)';
}

/// Vercel's bot protection intercepted the request and answered with a
/// challenge/block page instead of GraphQL data. Callers should back off
/// rather than hammering the endpoint.
final class BlockedException extends PostRepositoryException {
  const BlockedException(this.statusCode, Object error, StackTrace stackTrace)
    : super('BlockedException', error, stackTrace);

  /// The HTTP status code the bot protection answered with.
  final int statusCode;

  @override
  List<Object?> get props => [...super.props, statusCode];

  @override
  String toString() => 'BlockedException($statusCode)';
}

/// The response arrived but did not match the shape we expect, which usually
/// means the upstream GraphQL schema changed.
final class MalformedResponseException extends PostRepositoryException {
  const MalformedResponseException(Object error, StackTrace stackTrace)
    : super('MalformedResponseException', error, stackTrace);
}
