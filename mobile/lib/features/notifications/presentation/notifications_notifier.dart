import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/presentation/auth_notifier.dart';
import '../domain/notification_model.dart';
import '../../../../core/network/api_endpoints.dart';

class NotificationsState {
  final bool isLoading;
  final List<NotificationModel> notifications;
  final int unreadCount;
  final String? errorMessage;
  final bool isAccountDisabled;

  const NotificationsState({
    this.isLoading = false,
    this.notifications = const [],
    this.unreadCount = 0,
    this.errorMessage,
    this.isAccountDisabled = false,
  });

  NotificationsState copyWith({
    bool? isLoading,
    List<NotificationModel>? notifications,
    int? unreadCount,
    String? errorMessage,
    bool? isAccountDisabled,
  }) {
    return NotificationsState(
      isLoading: isLoading ?? this.isLoading,
      notifications: notifications ?? this.notifications,
      unreadCount: unreadCount ?? this.unreadCount,
      errorMessage: errorMessage,
      isAccountDisabled: isAccountDisabled ?? this.isAccountDisabled,
    );
  }
}

class NotificationsNotifier extends StateNotifier<NotificationsState> {
  final Ref _ref;

  NotificationsNotifier(this._ref) : super(const NotificationsState());

  Future<void> fetchUnreadCount() async {
    final authState = _ref.read(authNotifierProvider);
    if (!authState.isAuthenticated) {
      state = state.copyWith(unreadCount: 0);
      return;
    }
    try {
      final dio = _ref.read(dioClientProvider).dio;
      final res = await dio.get('/notifications/unread-count');
      final count = res.data['count'] as int? ?? 0;
      state = state.copyWith(unreadCount: count);
    } catch (_) {
      // Bỏ qua lỗi ngầm khi đếm unread
    }
  }

  Future<void> fetchNotifications({bool refresh = false}) async {
    final authState = _ref.read(authNotifierProvider);
    if (!authState.isAuthenticated) {
      state = state.copyWith(notifications: [], unreadCount: 0, isLoading: false);
      return;
    }

    if (!refresh && state.notifications.isEmpty) {
      state = state.copyWith(isLoading: true, errorMessage: null);
    }

    try {
      final dio = _ref.read(dioClientProvider).dio;
      final res = await dio.get('/notifications');
      final list = (res.data as List<dynamic>)
          .map((item) => NotificationModel.fromJson(item as Map<String, dynamic>))
          .toList();

      final unread = list.where((n) => !n.isRead).length;
      state = state.copyWith(
        isLoading: false,
        notifications: list,
        unreadCount: unread,
        errorMessage: null,
        isAccountDisabled: false,
      );
    } catch (e) {
      final body = e is DioException ? e.response?.data : null;
      final errorData = body is Map ? body['error'] : null;
      final errorCode = errorData is Map ? errorData['code'] : null;
      final accountDisabled = errorCode == 'ACCOUNT_DISABLED';

      state = state.copyWith(
        isLoading: false,
        notifications:
            accountDisabled ? const <NotificationModel>[] : null,
        unreadCount: accountDisabled ? 0 : null,
        isAccountDisabled: accountDisabled,
        errorMessage: accountDisabled
            ? 'Tài khoản đã bị khóa. Vui lòng liên hệ quản trị viên.'
            : 'Không thể tải thông báo. Vui lòng kiểm tra kết nối và thử lại.',
      );
    }
  }

  Future<void> markAsRead(int notificationId) async {
    try {
      final dio = _ref.read(dioClientProvider).dio;
      await dio.patch('/notifications/$notificationId/read');
      final updatedList = state.notifications.map((n) {
        if (n.id == notificationId) {
          return n.copyWith(isRead: true);
        }
        return n;
      }).toList();
      final unread = updatedList.where((n) => !n.isRead).length;
      state = state.copyWith(
        notifications: updatedList,
        unreadCount: unread,
      );
    } catch (_) {}
  }

  Future<void> markAllAsRead() async {
    try {
      final dio = _ref.read(dioClientProvider).dio;
      await dio.patch('/notifications/read-all');
      final updatedList = state.notifications.map((n) => n.copyWith(isRead: true)).toList();
      state = state.copyWith(
        notifications: updatedList,
        unreadCount: 0,
      );
    } catch (_) {}
  }

  Future<void> deleteNotification(int notificationId) async {
    final dio = _ref.read(dioClientProvider).dio;
    await dio.delete(ApiEndpoints.deleteNotification(notificationId));

    final updatedList =
        state.notifications.where((n) => n.id != notificationId).toList();

    final unread = updatedList.where((n) => !n.isRead).length;

    state = state.copyWith(
      notifications: updatedList,
      unreadCount: unread,
    );
  }


  Future<void> deleteReadNotifications() async {
    final dio = _ref.read(dioClientProvider).dio;
    await dio.delete(ApiEndpoints.deleteReadNotifications);

    final updatedList =
        state.notifications.where((n) => !n.isRead).toList();

    state = state.copyWith(
      notifications: updatedList,
    );
  }

}

final notificationsNotifierProvider =
    StateNotifierProvider<NotificationsNotifier, NotificationsState>((ref) {
  return NotificationsNotifier(ref);
});
