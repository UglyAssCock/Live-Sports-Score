enum AppErrorKind { offline, timeout, rateLimited, notConfigured, unauthorized, server, provider, unknown }

class AppException implements Exception {
  const AppException(this.kind, [this.message]);

  final AppErrorKind kind;
  final String? message;

  bool get isRetryable =>
      kind == AppErrorKind.offline ||
      kind == AppErrorKind.timeout ||
      kind == AppErrorKind.server ||
      kind == AppErrorKind.rateLimited;

  @override
  String toString() => 'AppException($kind${message == null ? '' : ': $message'})';
}
