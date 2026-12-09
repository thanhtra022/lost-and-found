import 'dart:async';
import 'package:dio/dio.dart';
import '../errors/app_error.dart';
import '../storage/secure_storage_service.dart';
import 'api_endpoints.dart';

class DioClient {
  late final Dio dio;
  final SecureStorageService storageService;
  final void Function(String? reason)? onSessionInvalidated;
  Completer<String?>? _refreshCompleter;

  DioClient({
    required this.storageService,
    this.onSessionInvalidated,
  }) {
    dio = Dio(
      BaseOptions(
        baseUrl: ApiEndpoints.baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    dio.interceptors.add(
      QueuedInterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await storageService.getAccessToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
        onError: (DioException error, handler) async {
          final statusCode = error.response?.statusCode;

          // 1. Tài khoản bị Admin khóa (403 ACCOUNT_DISABLED) -> xóa token & đá về màn Login
          if (statusCode == 403 && error.response?.data is Map) {
            final errBody = error.response!.data['error'];
            if (errBody is Map && errBody['code'] == 'ACCOUNT_DISABLED') {
              await storageService.clearAll();
              onSessionInvalidated?.call(
                'Tài khoản của bạn đã bị khóa bởi quản trị viên',
              );
              return handler.next(error);
            }
          }

          // 2. Hết hạn / mất hiệu lực Access Token (401)
          if (statusCode == 401) {
            final requestPath = error.requestOptions.path;
            final alreadyRetried = error.requestOptions.extra['_retried'] == true;
            final hadAuthHeader =
                error.requestOptions.headers.containsKey('Authorization');

            // Không xử lý refresh nếu đang gọi login/refresh hoặc khách chưa đăng nhập
            if (!hadAuthHeader ||
                requestPath.contains(ApiEndpoints.login) ||
                requestPath.contains(ApiEndpoints.refresh)) {
              return handler.next(error);
            }

            // Nếu đã retry 1 lần mà vẫn 401 -> dừng ngay, xóa token & đăng xuất (chống vòng lặp)
            if (alreadyRetried) {
              await storageService.clearAll();
              onSessionInvalidated?.call(
                'Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại',
              );
              return handler.next(error);
            }

            try {
              final newAccessToken = await _handleTokenRefresh();
              if (newAccessToken != null) {
                final originalRequest = error.requestOptions;
                originalRequest.extra['_retried'] = true;
                originalRequest.headers['Authorization'] =
                    'Bearer $newAccessToken';

                final retryResponse = await dio.fetch(originalRequest);
                return handler.resolve(retryResponse);
              } else {
                // Refresh thất bại (token đã bị thu hồi hoặc hết hạn) -> xóa sạch token & đăng xuất
                await storageService.clearAll();
                onSessionInvalidated?.call(
                  'Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại',
                );
              }
            } catch (_) {
              await storageService.clearAll();
              onSessionInvalidated?.call(
                'Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại',
              );
            }
          }
          return handler.next(error);
        },
      ),
    );
  }

  // Quản lý refresh token với hàng đợi tránh race condition
  Future<String?> _handleTokenRefresh() async {
    if (_refreshCompleter != null && !_refreshCompleter!.isCompleted) {
      return await _refreshCompleter!.future;
    }

    _refreshCompleter = Completer<String?>();

    try {
      final refreshToken = await storageService.getRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        _refreshCompleter!.complete(null);
        return null;
      }

      // Tạo client riêng biệt không qua interceptor để gọi refresh
      final refreshDio = Dio(BaseOptions(baseUrl: ApiEndpoints.baseUrl));
      final response = await refreshDio.post(
        ApiEndpoints.refresh,
        data: {'refresh_token': refreshToken},
      );

      if (response.statusCode == 200 && response.data != null) {
        final newAccess = response.data['access_token'] as String;
        final newRefresh = response.data['refresh_token'] as String;

        await storageService.saveAccessToken(newAccess);
        await storageService.saveRefreshToken(newRefresh);

        _refreshCompleter!.complete(newAccess);
        return newAccess;
      }
    } catch (e) {
      _refreshCompleter!.complete(null);
    } finally {
      _refreshCompleter = null;
    }

    return null;
  }

  // Parse response sang AppError khi có lỗi
  AppError handleError(dynamic error) {
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout) {
        return AppError.timeout();
      }
      if (error.type == DioExceptionType.connectionError) {
        return AppError.network();
      }
      if (error.response?.data is Map<String, dynamic>) {
        return AppError.fromMap(
          error.response!.data as Map<String, dynamic>,
          statusCode: error.response?.statusCode,
        );
      }
      return AppError(
        code: 'HTTP_${error.response?.statusCode ?? 500}',
        message: error.message ?? 'Đã xảy ra sự cố khi gọi máy chủ',
        statusCode: error.response?.statusCode,
      );
    }
    return AppError(code: 'UNKNOWN_ERROR', message: error.toString());
  }
}
