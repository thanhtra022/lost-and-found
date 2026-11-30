import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:dio/dio.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/presentation/auth_notifier.dart';
import '../notifications_notifier.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(notificationsNotifierProvider.notifier).fetchNotifications();
    });
  }

  String _formatTime(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);

    if (diff.inSeconds < 60) {
      return 'Vừa xong';
    } else if (diff.inMinutes < 60) {
      return '${diff.inMinutes} phút trước';
    } else if (diff.inHours < 24) {
      return '${diff.inHours} giờ trước';
    } else if (diff.inDays < 7) {
      return '${diff.inDays} ngày trước';
    } else {
      return DateFormat('dd/MM/yyyy HH:mm').format(dt);
    }
  }

  IconData _getIconForType(String type) {
    switch (type) {
      case 'post_approved':
        return Icons.check_circle_outline;
      case 'post_rejected':
        return Icons.highlight_off_outlined;
      case 'claim_received':
        return Icons.assignment_ind_outlined;
      case 'claim_accepted':
        return Icons.verified_outlined;
      case 'claim_rejected':
        return Icons.cancel_outlined;
      case 'post_resolved':
        return Icons.celebration_outlined;
      case 'comment_added':
        return Icons.chat_bubble_outline;
      default:
        return Icons.notifications_active_outlined;
    }
  }

  Color _getColorForType(String type) {
    switch (type) {
      case 'post_approved':
      case 'post_resolved':
        return AppColors.success;
      case 'post_rejected':
      case 'claim_rejected':
        return AppColors.error;
      case 'claim_accepted':
        return const Color(0xFFD97706);
      case 'claim_received':
        return const Color(0xFF2563EB);
      case 'comment_added':
        return AppColors.primary;
      default:
        return AppColors.primary;
    }
  }


    Future<void> _confirmDeleteNotification(int notificationId) async {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Xóa thông báo'),
          content: const Text('Bạn có chắc muốn xóa thông báo này?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Xóa'),
            ),
          ],
        ),
      );

      if (confirmed != true) return;

      try {
        await ref
            .read(notificationsNotifierProvider.notifier)
            .deleteNotification(notificationId);

        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đã xóa thông báo'),
            backgroundColor: AppColors.success,
          ),
        );
      } on DioException catch (e) {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Không thể xóa thông báo: ${e.message}'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }

    Future<void> _confirmDeleteReadNotifications() async {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Xóa thông báo đã đọc'),
          content: const Text('Bạn có chắc muốn xóa tất cả thông báo đã đọc?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Xóa'),
            ),
          ],
        ),
      );

      if (confirmed != true) return;

      try {
        await ref
            .read(notificationsNotifierProvider.notifier)
            .deleteReadNotifications();

        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đã xóa thông báo đã đọc'),
            backgroundColor: AppColors.success,
          ),
        );
      } on DioException catch (e) {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Không thể xóa thông báo: ${e.message}'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final notifState = ref.watch(notificationsNotifierProvider);

    if (!authState.isAuthenticated) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          title: const Text('Thông báo', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          backgroundColor: Colors.white,
          foregroundColor: AppColors.primary,
          elevation: 0,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.notifications_off_outlined, size: 64, color: Color(0xFF94A3B8)),
                const SizedBox(height: 16),
                const Text(
                  'Vui lòng đăng nhập',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Bạn cần đăng nhập bằng tài khoản trường để nhận thông báo về bài đăng và yêu cầu nhận lại đồ.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: () => context.push('/auth'),
                  icon: const Icon(Icons.login, size: 18),
                  label: const Text('Đăng nhập ngay'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final hasUnread = notifState.notifications.any((n) => !n.isRead);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Thông báo', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.primary,
        elevation: 0.5,
        actions: [
          if (notifState.notifications.any((n) => n.isRead))
            IconButton(
              tooltip: 'Xóa thông báo đã đọc',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: _confirmDeleteReadNotifications,
            ),

          if (hasUnread)
            TextButton.icon(
              onPressed: () {
                ref.read(notificationsNotifierProvider.notifier).markAllAsRead();
              },
              icon: const Icon(Icons.done_all, size: 18, color: AppColors.primary),
              label: const Text(
                'Đọc tất cả',
                style: TextStyle(color: AppColors.primary, fontSize: 13, fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
      body: Builder(
        builder: (context) {
          if (notifState.isLoading && notifState.notifications.isEmpty) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (notifState.errorMessage != null && notifState.notifications.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error_outline, size: 56, color: AppColors.error),
                    const SizedBox(height: 12),
                    Text(
                      notifState.errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: notifState.isAccountDisabled
                          ? () async {
                              await ref.read(authNotifierProvider.notifier).logout();
                              if (!context.mounted) return;
                              context.go('/auth');
                            }
                          : () {
                              ref
                                  .read(notificationsNotifierProvider.notifier)
                                  .fetchNotifications(refresh: true);
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                      ),
                      child: Text(
                        notifState.isAccountDisabled
                            ? 'Về màn hình đăng nhập'
                            : 'Thử lại',
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          if (notifState.notifications.isEmpty) {
            return RefreshIndicator(
              onRefresh: () => ref.read(notificationsNotifierProvider.notifier).fetchNotifications(refresh: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  SizedBox(height: MediaQuery.of(context).size.height * 0.25),
                  const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.notifications_none, size: 64, color: Color(0xFF94A3B8)),
                        SizedBox(height: 12),
                        Text(
                          'Chưa có thông báo nào mới',
                          style: TextStyle(fontSize: 16, color: Color(0xFF475569), fontWeight: FontWeight.bold),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Thông báo về bài đăng và yêu cầu nhận đồ sẽ hiển thị ở đây.',
                          style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () => ref.read(notificationsNotifierProvider.notifier).fetchNotifications(refresh: true),
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              itemCount: notifState.notifications.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final notif = notifState.notifications[index];
                final iconColor = _getColorForType(notif.type);
                final icon = _getIconForType(notif.type);

                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      if (!notif.isRead) {
                        ref.read(notificationsNotifierProvider.notifier).markAsRead(notif.id);
                      }
                      final postId = notif.data?['post_id'];
                      if (postId != null) {
                        context.push('/post/$postId');
                      }
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Ink(
                      decoration: BoxDecoration(
                        color: notif.isRead ? Colors.white : const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: notif.isRead ? const Color(0xFFE2E8F0) : const Color(0xFFBFDBFE),
                          width: notif.isRead ? 1 : 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.02),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14.0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: iconColor.withValues(alpha: 0.12),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(icon, color: iconColor, size: 22),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          notif.title,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: notif.isRead ? FontWeight.w600 : FontWeight.bold,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Xóa thông báo',
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 20,
                                          color: AppColors.error,
                                        ),
                                        onPressed: () => _confirmDeleteNotification(notif.id),
                                      ),
                                      if (!notif.isRead)
                                        Container(
                                          margin: const EdgeInsets.only(left: 6, top: 4),
                                          width: 8,
                                          height: 8,
                                          decoration: const BoxDecoration(
                                            color: Color(0xFF2563EB),
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    notif.body,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: AppColors.textSecondary,
                                      height: 1.35,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      const Icon(Icons.access_time, size: 12, color: Color(0xFF94A3B8)),
                                      const SizedBox(width: 4),
                                      Text(
                                        _formatTime(notif.createdAt),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFF94A3B8),
                                        ),
                                      ),
                                      if (notif.data?['post_id'] != null) ...[
                                        const Spacer(),
                                        const Text(
                                          'Xem chi tiết ›',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFF2563EB),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
