/// Exceptions that control the framework request lifecycle.
library;

class HttpException implements Exception {
  final int status;
  final String message;

  const HttpException(this.status, [this.message = '']);

  @override
  String toString() =>
      'HttpException($status${message.isEmpty ? '' : ', $message'})';
}

class NotFound extends HttpException {
  const NotFound([String message = 'Not Found']) : super(404, message);
}

class Forbidden extends HttpException {
  const Forbidden([String message = 'Forbidden']) : super(403, message);
}

class Unauthorized extends HttpException {
  const Unauthorized([String message = 'Unauthorized']) : super(401, message);
}

class BadRequest extends HttpException {
  const BadRequest([String message = 'Bad Request']) : super(400, message);
}

/// Throw from a page, loader, middleware or action to redirect the client.
class Redirect implements Exception {
  final String location;
  final int status;

  const Redirect(this.location, {this.status = 307});

  @override
  String toString() => 'Redirect($status, $location)';
}
