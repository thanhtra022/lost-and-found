import 'dart:async';
import 'package:dio/dio.dart';
import '../errors/app_error.dart';
import '../storage/secure_storage_service.dart';
import 'api_endpoints.dart';

class DioClient {
  late final Dio dio;
  final SecureStorageService storageService;
  Completer<String?>? _refreshCompleter;

  DioClient({required this.storageService}) {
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
          // Bắt mã lỗi 401 Unauthorized để refresh token
          if (error.response?.statusCode == 401) {
            final requestPath = error.requestOptions.path;
            
            // Không refresh nếu chính request login/refresh bị 401
            if (requestPath.contains(ApiEndpoints.login) || 
                requestPath.contains(ApiEndpoints.refresh)) {
              return handler.next(error);
            }

            try {
              final newAccessToken = await _handleTokenRefresh();
              if (newAccessToken != null) {
                // Retry lại request ban đầu với token mới
                final originalRequest = error.requestOptions;
                originalRequest.headers['Authorization'] = 'Bearer $newAccessToken';
                
                final retryResponse = await dio.fetch(originalRequest);
                return handler.resolve(retryResponse);
              }
            } catch (_) {
              await storageService.clearAll();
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
