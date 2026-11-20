import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/presentation/auth_notifier.dart';
import '../domain/notification_model.dart';

class NotificationsState {
  final bool isLoading;
  final List<NotificationModel> notifications;
  final int unreadCount;
  final String? errorMessage;

  const NotificationsState({
    this.isLoading = false,
    this.notifications = const [],
    this.unreadCount = 0,
    this.errorMessage,
  });

  NotificationsState copyWith({
    bool? isLoading,
    List<NotificationModel>? notifications,
    int? unreadCount,
    String? errorMessage,
  }) {
    return NotificationsState(
      isLoading: isLoading ?? this.isLoading,
      notifications: notifications ?? this.notifications,
      unreadCount: unreadCount ?? this.unreadCount,
      errorMessage: errorMessage,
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
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Không thể tải thông báo: $e',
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
}

final notificationsNotifierProvider =
    StateNotifierProvider<NotificationsNotifier, NotificationsState>((ref) {
  return NotificationsNotifier(ref);
});
