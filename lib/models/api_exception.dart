class GyjApiException implements Exception {
  const GyjApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

String formatApiError(Object error) => error is GyjApiException
    ? error.message
    : 'Ocurrió un error inesperado. Intenta nuevamente.';
