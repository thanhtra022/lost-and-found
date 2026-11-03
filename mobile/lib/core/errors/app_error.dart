import 'package:dio/dio.dart';

class AppError {
  final String code;
  final String message;
  final int? statusCode;
  final List<dynamic>? details;

  const AppError({
    required this.code,
    required this.message,
    this.statusCode,
    this.details,
  });

  factory AppError.fromMap(Map<String, dynamic> map, {int? statusCode}) {
    final errorData = map['error'] is Map<String, dynamic> ? map['error'] : map;
    return AppError(
      code: errorData['code'] as String? ?? 'UNKNOWN_ERROR',
      message: errorData['message'] as String? ?? 'Đã xảy ra lỗi không xác định',
      statusCode: statusCode,
      details: errorData['details'] as List<dynamic>?,
    );
  }

  factory AppError.client(String message) {
    return AppError(code: 'CLIENT_ERROR', message: message);
  }

  factory AppError.fromDioException(DioException e) {
    if (e.response != null && e.response?.data != null && e.response?.data is Map<String, dynamic>) {
      return AppError.fromMap(e.response!.data as Map<String, dynamic>, statusCode: e.response?.statusCode);
    }
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return AppError.timeout();
      case DioExceptionType.connectionError:
        return AppError.network();
      default:
        return AppError(
          code: 'NETWORK_ERROR',
          message: e.message ?? 'Đã xảy ra lỗi kết nối',
          statusCode: e.response?.statusCode,
        );
    }
  }

  factory AppError.network([String? message]) {
    return AppError(
      code: 'NETWORK_ERROR',
      message: message ?? 'Không có kết nối mạng. Vui lòng kiểm tra lại WiFi/4G.',
    );
  }

  factory AppError.timeout() {
    return const AppError(
      code: 'TIMEOUT_ERROR',
      message: 'Thời gian kết nối quá hạn. Vui lòng thử lại.',
    );
  }

  factory AppError.unauthorized([String? message]) {
    return AppError(
      code: 'UNAUTHORIZED',
      message: message ?? 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
      statusCode: 401,
    );
  }

  @override
  String toString() => 'AppError(code: $code, message: $message, statusCode: $statusCode)';
}
