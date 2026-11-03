import 'package:dio/dio.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/errors/result.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../domain/user_model.dart';

class AuthRepository {
  final DioClient dioClient;
  final SecureStorageService storageService;

  AuthRepository({
    required this.dioClient,
    required this.storageService,
  });

  Future<Result<UserModel>> register({
    required String email,
    required String password,
    required String fullName,
    String? phone,
    String? userCode,
    String? department,
  }) async {
    try {
      final response = await dioClient.dio.post(
        ApiEndpoints.register,
        data: {
          'email': email.trim(),
          'password': password,
          'full_name': fullName.trim(),
          if (phone != null && phone.isNotEmpty) 'phone': phone.trim(),
          if (userCode != null && userCode.isNotEmpty) 'user_code': userCode.trim(),
          if (department != null && department.isNotEmpty) 'department': department.trim(),
        },
      );

      final user = UserModel.fromJson(response.data as Map<String, dynamic>);
      return Result.success(user);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<UserModel>> verifyEmail({
    required String email,
    required String code,
  }) async {
    try {
      final response = await dioClient.dio.post(
        ApiEndpoints.verifyEmail,
        data: {
          'email': email.trim(),
          'code': code.trim(),
        },
      );

      final user = UserModel.fromJson(response.data as Map<String, dynamic>);
      return Result.success(user);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<String>> resendVerification({required String email}) async {
    try {
      final response = await dioClient.dio.post(
        ApiEndpoints.resendVerification,
        data: {'email': email.trim()},
      );

      final message = response.data['message'] as String? ?? 'Đã gửi lại mã OTP';
      return Result.success(message);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<UserModel>> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await dioClient.dio.post(
        ApiEndpoints.login,
        data: {
          'email': email.trim(),
          'password': password,
        },
      );

      final data = response.data as Map<String, dynamic>;
      final accessToken = data['access_token'] as String;
      final refreshToken = data['refresh_token'] as String;
      final user = UserModel.fromJson(data['user'] as Map<String, dynamic>);

      // Lưu trữ token và thông tin user
      await storageService.saveTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
      await storageService.saveUserId(user.id.toString());
      await storageService.saveUserRole(user.role);

      return Result.success(user);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<UserModel>> getMe() async {
    try {
      final response = await dioClient.dio.get(ApiEndpoints.userMe);
      final user = UserModel.fromJson(response.data as Map<String, dynamic>);
      return Result.success(user);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<void>> logout() async {
    try {
      final refreshToken = await storageService.getRefreshToken();
      if (refreshToken != null) {
        await dioClient.dio.post(
          ApiEndpoints.logout,
          data: {'refresh_token': refreshToken},
        );
      }
    } catch (_) {
      // Best effort logout
    } finally {
      await storageService.clearAll();
    }
    return Result.success(null);
  }

  Future<Result<String>> forgotPassword({required String email}) async {
    try {
      final response = await dioClient.dio.post(
        ApiEndpoints.forgotPassword,
        data: {'email': email.trim()},
      );
      final message = response.data['message'] as String? ?? 'Vui lòng kiểm tra email';
      return Result.success(message);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<String>> verifyResetCode({
    required String email,
    required String code,
  }) async {
    try {
      final response = await dioClient.dio.post(
        ApiEndpoints.verifyResetCode,
        data: {
          'email': email.trim(),
          'code': code.trim(),
        },
      );
      final resetToken = response.data['reset_token'] as String;
      return Result.success(resetToken);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<String>> resetPassword({
    required String resetToken,
    required String newPassword,
  }) async {
    try {
      final response = await dioClient.dio.post(
        ApiEndpoints.resetPassword,
        data: {
          'reset_token': resetToken,
          'new_password': newPassword,
        },
      );
      final message = response.data['message'] as String? ?? 'Đặt lại mật khẩu thành công';
      return Result.success(message);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<UserModel>> updateProfile({
    String? fullName,
    String? phone,
    String? department,
    String? avatarUrl,
  }) async {
    try {
      final data = <String, dynamic>{};
      if (fullName != null) data['full_name'] = fullName.trim();
      if (phone != null) data['phone'] = phone.trim();
      if (department != null) data['department'] = department.trim();
      if (avatarUrl != null) data['avatar_url'] = avatarUrl.trim();

      final response = await dioClient.dio.patch(
        ApiEndpoints.userMe,
        data: data,
      );
      final updatedUser = UserModel.fromJson(response.data as Map<String, dynamic>);
      return Result.success(updatedUser);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<String>> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    try {
      final response = await dioClient.dio.patch(
        ApiEndpoints.updatePassword,
        data: {
          'old_password': oldPassword,
          'new_password': newPassword,
        },
      );
      final message = response.data['message'] as String? ?? 'Đổi mật khẩu thành công';
      return Result.success(message);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<String>> uploadAvatar({
    required List<int> imageBytes,
    required String fileName,
  }) async {
    try {
      final formData = FormData.fromMap({
        'file': MultipartFile.fromBytes(
          imageBytes,
          filename: fileName,
        ),
      });

      final response = await dioClient.dio.post(
        ApiEndpoints.uploadImage,
        data: formData,
      );
      final secureUrl = response.data['secure_url'] as String? ?? response.data['url'] as String;
      return Result.success(secureUrl);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }
}
