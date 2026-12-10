import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../data/auth_repository.dart';
import 'auth_state.dart';
import 'package:flutter/material.dart';
import '../../../core/router/app_router.dart';

final secureStorageProvider = Provider<SecureStorageService>((ref) {
  return SecureStorageService();
});

final Provider<DioClient> dioClientProvider = Provider<DioClient>((ref) {
  final storage = ref.watch(secureStorageProvider);
  return DioClient(
    storageService: storage,
    onSessionInvalidated: (reason) {
      ref.read(authNotifierProvider.notifier).forceLogout(reason);
    },
  );
});

final Provider<AuthRepository> authRepositoryProvider =
    Provider<AuthRepository>((ref) {
  final dioClient = ref.watch(dioClientProvider);
  final storage = ref.watch(secureStorageProvider);
  return AuthRepository(dioClient: dioClient, storageService: storage);
});

final StateNotifierProvider<AuthNotifier, AuthState> authNotifierProvider =
    StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final repository = ref.watch(authRepositoryProvider);
  return AuthNotifier(repository: repository);
});

class AuthNotifier extends StateNotifier<AuthState> {
  final AuthRepository repository;

  AuthNotifier({required this.repository}) : super(const AuthState()) {
    checkAuthStatus();
  }

  Future<void> checkAuthStatus() async {
    state = state.copyWith(status: AuthStatus.loading);
    final token = await repository.storageService.getAccessToken();
    if (token == null || token.isEmpty) {
      state = state.copyWith(status: AuthStatus.unauthenticated);
      return;
    }

    final result = await repository.getMe();
    result.when(
      success: (user) {
        state = state.copyWith(
          status: AuthStatus.authenticated,
          user: user,
          errorMessage: null,
        );
      },
      failure: (error) {
        state = state.copyWith(
          status: AuthStatus.unauthenticated,
          errorMessage: error.message,
        );
      },
    );
  }

  Future<bool> login(String email, String password) async {
    state = state.copyWith(status: AuthStatus.loading, errorMessage: null);

    final result = await repository.login(email: email, password: password);
    return result.when(
      success: (user) {
        state = state.copyWith(
          status: AuthStatus.authenticated,
          user: user,
          errorMessage: null,
          requiresOtp: false,
        );
        return true;
      },
            failure: (error) {
        if (error.code == 'EMAIL_NOT_VERIFIED') {
          state = state.copyWith(
            status: AuthStatus.unauthenticated,
            errorMessage: error.message,
            errorCode: error.code,
            retryAfterSeconds: null,
            requiresOtp: true,
            pendingEmail: email,
          );
        } else if (error.code == 'LOGIN_LOCKED') {
          int retryAfterSeconds = 300;

          if (error.details != null && error.details!.isNotEmpty) {
            final detail = error.details!.first;

            if (detail is Map && detail['retry_after_seconds'] is int) {
              retryAfterSeconds =
                  detail['retry_after_seconds'] as int;
            }
          }

          state = state.copyWith(
            status: AuthStatus.unauthenticated,
            errorMessage: error.message,
            errorCode: error.code,
            retryAfterSeconds: retryAfterSeconds,
            requiresOtp: false,
          );
        } else {
          state = state.copyWith(
            status: AuthStatus.error,
            errorMessage: error.message,
            errorCode: error.code,
            retryAfterSeconds: null,
            requiresOtp: false,
          );
        }

        return false;
      },
    );
  }

  Future<bool> register({
    required String email,
    required String password,
    required String fullName,
    String? phone,
    String? userCode,
    String? department,
  }) async {
    state = state.copyWith(status: AuthStatus.loading, errorMessage: null);

    final result = await repository.register(
      email: email,
      password: password,
      fullName: fullName,
      phone: phone,
      userCode: userCode,
      department: department,
    );

    return result.when(
      success: (user) {
        state = state.copyWith(
          status: AuthStatus.unauthenticated,
          requiresOtp: false,
          pendingEmail: null,
          errorMessage: null,
          errorCode: null,
          retryAfterSeconds: null,
        );
        return true;
      },
      failure: (error) {
        state = state.copyWith(
          status: AuthStatus.error,
          errorMessage: error.message,
        );
        return false;
      },
    );
  }

  Future<bool> verifyEmail(String email, String code) async {
    state = state.copyWith(status: AuthStatus.loading, errorMessage: null);

    final result = await repository.verifyEmail(email: email, code: code);
    return result.when(
      success: (user) {
        state = state.copyWith(
          requiresOtp: false,
          pendingEmail: null,
          errorMessage: null,
        );
        return true;
      },
      failure: (error) {
        state = state.copyWith(
          status: AuthStatus.error,
          errorMessage: error.message,
        );
        return false;
      },
    );
  }

  void clearOtpRequirement() {
    state = state.copyWith(
      requiresOtp: false,
      pendingEmail: null,
      errorMessage: null,
    );
  }

  Future<bool> resendOtp(String email) async {
    final result = await repository.resendVerification(email: email);
    return result.when(
      success: (_) => true,
      failure: (error) {
        state = state.copyWith(errorMessage: error.message);
        return false;
      },
    );
  }

  Future<bool> updateProfile({
    String? fullName,
    String? phone,
    String? department,
  }) async {
    final result = await repository.updateProfile(
      fullName: fullName,
      phone: phone,
      department: department,
    );

    return result.when(
      success: (updatedUser) {
        state = state.copyWith(user: updatedUser, errorMessage: null);
        return true;
      },
      failure: (error) {
        state = state.copyWith(errorMessage: error.message);
        return false;
      },
    );
  }

  Future<String?> uploadAndSetAvatar({
    required List<int> imageBytes,
    required String fileName,
  }) async {
    final uploadResult = await repository.uploadAvatar(
      imageBytes: imageBytes,
      fileName: fileName,
    );

    return await uploadResult.when(
      success: (avatarUrl) async {
        final profileResult =
            await repository.updateProfile(avatarUrl: avatarUrl);
        return profileResult.when(
          success: (updatedUser) {
            state = state.copyWith(user: updatedUser, errorMessage: null);
            return avatarUrl;
          },
          failure: (error) {
            state = state.copyWith(errorMessage: error.message);
            return null;
          },
        );
      },
      failure: (error) {
        state = state.copyWith(errorMessage: error.message);
        return null;
      },
    );
  }

  Future<String?> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    final result = await repository.changePassword(
      oldPassword: oldPassword,
      newPassword: newPassword,
    );

    return result.when(
      success: (msg) => msg,
      failure: (error) {
        state = state.copyWith(errorMessage: error.message);
        return null;
      },
    );
  }

  Future<void> logout() async {
    state = state.copyWith(status: AuthStatus.loading);
    await repository.logout();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  void forceLogout([String? reason]) {
    // Chống gọi trùng nhiều lần khi nhiều API cùng báo 401/403 song song
    if (state.status == AuthStatus.unauthenticated) return;

    state = AuthState(
      status: AuthStatus.unauthenticated,
      errorMessage: reason,
    );

    final ctx = AppRouter.rootNavigatorKey.currentContext;
    if (ctx != null && reason != null && reason.isNotEmpty) {
      ScaffoldMessenger.of(ctx)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(reason),
            backgroundColor: Colors.red.shade700,
            duration: const Duration(seconds: 4),
          ),
        );
    }
    AppRouter.router.go('/auth');
  }
}
