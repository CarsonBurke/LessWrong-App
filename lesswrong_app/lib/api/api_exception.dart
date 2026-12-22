/// Everything that can go wrong talking to LessWrong.
///
/// The hierarchy is sealed, so UI code can switch over it exhaustively and
/// never has to interpret error strings.
sealed class ApiException implements Exception {
  const ApiException(this.message);

  final String message;

  /// Whether trying the same request again might succeed.
  bool get isRetryable => true;

  @override
  String toString() => 'ApiException: $message';
}

/// The request never got an answer: offline, DNS failure, timeout.
final class NetworkException extends ApiException {
  const NetworkException(super.message, {this.mayHaveArrived = false});

  /// Something was to be changed, and it may have been: only the answer is
  /// known to be missing.
  final bool mayHaveArrived;
}

/// The server answered with a non-200 status.
final class ServerException extends ApiException {
  const ServerException(this.statusCode, super.message);

  final int statusCode;
}

/// The server is asking us to slow down, or refusing automated traffic.
final class ThrottledException extends ApiException {
  const ThrottledException(super.message, {this.retryAfter});

  final Duration? retryAfter;
}

/// GraphQL executed the request and reported an error, for example a failed
/// permission check or a comment rate limit. [message] is written by the
/// server for people and safe to show.
final class RequestRejectedException extends ApiException {
  const RequestRejectedException(super.message, {this.code});

  final String? code;

  @override
  bool get isRetryable => false;
}

/// The action needs an account and nobody is signed in.
final class NotSignedInException extends ApiException {
  const NotSignedInException() : super('Not signed in');

  @override
  bool get isRetryable => false;
}

/// The document does not exist, or this user may not see it.
final class NotFoundException extends ApiException {
  const NotFoundException([super.message = 'Not found']);

  @override
  bool get isRetryable => false;
}

/// The response did not have the shape the app expects.
final class MalformedResponseException extends ApiException {
  const MalformedResponseException(super.message);
}
