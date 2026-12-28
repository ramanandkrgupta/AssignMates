/// An expected failure, with a message that is safe to show to the user.
class AppException implements Exception {
  final String message;
  const AppException(this.message);

  @override
  String toString() => message;
}

/// Turns any error into text for the user, without technical details.
String messageFor(Object error) =>
    error is AppException ? error.message : 'Something went wrong. Please try again.';
