import '../domain/user_model.dart';

enum AuthStatus {
  initial,
  loading,
  authenticated,
  unauthenticated,
  error,
}

class AuthState {
  final AuthStatus status;
  final UserModel? user;
  final String? errorMessage;
  final bool requiresOtp;
  final String? pendingEmail;
  final String? errorCode;
  final int? retryAfterSeconds;

  const AuthState({
    this.status = AuthStatus.initial,
    this.user,
    this.errorMessage,
    this.requiresOtp = false,
    this.pendingEmail,
    this.errorCode,
    this.retryAfterSeconds,
  });

  bool get isAuthenticated => status == AuthStatus.authenticated && user != null;
  bool get isLoading => status == AuthStatus.loading;

    AuthState copyWith({
    AuthStatus? status,
    UserModel? user,
    String? errorMessage,
    bool? requiresOtp,
    String? pendingEmail,
    String? errorCode,
    int? retryAfterSeconds,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      errorMessage: errorMessage,
      requiresOtp: requiresOtp ?? this.requiresOtp,
      pendingEmail: pendingEmail ?? this.pendingEmail,
      errorCode: errorCode,
      retryAfterSeconds: retryAfterSeconds,
    );
  }
}
