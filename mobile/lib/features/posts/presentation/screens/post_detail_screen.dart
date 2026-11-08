import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../auth/presentation/auth_notifier.dart';
import '../../domain/post_model.dart';
import '../posts_notifier.dart';

final postDetailProvider = FutureProvider.family<PostModel, int>((ref, postId) async {
  final repository = ref.watch(postsRepositoryProvider);
  final result = await repository.getPostDetail(postId);
  return result.when(
    success: (post) => post,
    failure: (error) => throw Exception(error.message),
  );
});

class PostDetailScreen extends ConsumerStatefulWidget {
  final int postId;

  const PostDetailScreen({super.key, required this.postId});

  @override
  ConsumerState<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends ConsumerState<PostDetailScreen> {
  int _currentImageIndex = 0;
  bool? _isBookmarked;
  bool _isTogglingBookmark = false;

  Future<void> _toggleBookmark(PostModel post) async {
    final currentUser = ref.read(authNotifierProvider).user;
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Vui lòng đăng nhập để lưu tin'),
          action: SnackBarAction(
            label: 'Đăng nhập',
            textColor: Colors.amber,
            onPressed: () => context.push('/auth'),
          ),
        ),
      );
      return;
    }

    final currentStatus = _isBookmarked ?? post.isBookmarked;
    final targetStatus = !currentStatus;

    setState(() {
      _isBookmarked = targetStatus;
      _isTogglingBookmark = true;
    });

    final res = await ref.read(postsRepositoryProvider).toggleBookmark(widget.postId);
    if (!mounted) return;

    setState(() => _isTogglingBookmark = false);

    res.when(
      success: (serverBookmarked) {
        setState(() => _isBookmarked = serverBookmarked);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(serverBookmarked ? 'Đã lưu tin vào danh sách yêu thích' : 'Đã bỏ lưu tin'),
            duration: const Duration(seconds: 2),
            backgroundColor: serverBookmarked ? AppColors.primary : const Color(0xFF475569),
          ),
        );
      },
      failure: (error) {
        setState(() => _isBookmarked = currentStatus);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Không thể cập nhật: ${error.message}'),
            backgroundColor: AppColors.error,
          ),
        );
      },
    );
  }

  Future<void> _makePhoneCall(String phoneNumber) async {
    final uri = Uri.parse('tel:$phoneNumber');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể gọi tới số $phoneNumber')),
        );
      }
    }
  }

  void _confirmDeletePost(PostModel post) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận xóa bài viết', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text('Bạn có chắc chắn muốn xóa bài viết "${post.title}"?\n\nHành động này không thể hoàn tác.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () {
              Navigator.pop(ctx);
              _deletePost(post.id);
            },
            child: const Text('Xóa bài', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _deletePost(int postId) async {
    try {
      final res = await ref.read(postsRepositoryProvider).deletePost(postId);
      if (!mounted) return;
      res.when(
        success: (_) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Đã xóa bài viết thành công'),
              backgroundColor: AppColors.success,
            ),
          );
          if (context.canPop()) {
            context.pop(true);
          } else {
            context.go('/home');
          }
        },
        failure: (err) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Lỗi khi xóa bài: ${err.message}'),
              backgroundColor: AppColors.error,
            ),
          );
        },
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Lỗi: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final postAsync = ref.watch(postDetailProvider(widget.postId));
    final currentUser = ref.watch(authNotifierProvider).user;

    return postAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Chi tiết tin')),
        body: const LoadingShimmerView(itemCount: 3),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Chi tiết tin')),
        body: ErrorRetryView(
          message: error.toString().replaceFirst('Exception: ', ''),
          onRetry: () => ref.refresh(postDetailProvider(widget.postId)),
        ),
      ),
      data: (post) {
        final isOwner = post.isOwner || (currentUser != null && currentUser.id == post.userId);
        final isLost = post.isLost;
        final hasImages = post.images.isNotEmpty;

        return Scaffold(
          backgroundColor: Colors.white,
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              tooltip: 'Quay lại',
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/home');
                }
              },
            ),
            title: Text(
              isLost ? 'Tin báo mất đồ' : 'Tin nhặt được đồ',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            actions: [
              IconButton(
                icon: _isTogglingBookmark
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        (_isBookmarked ?? post.isBookmarked) ? Icons.bookmark : Icons.bookmark_border,
                        color: (_isBookmarked ?? post.isBookmarked) ? Colors.amber : Colors.white,
                      ),
                tooltip: (_isBookmarked ?? post.isBookmarked) ? 'Bỏ lưu tin' : 'Lưu tin',
                onPressed: _isTogglingBookmark ? null : () => _toggleBookmark(post),
              ),
              IconButton(
                icon: const Icon(Icons.share_outlined),
                tooltip: 'Chia sẻ bài viết',
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: Uri.base.toString()));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Đã sao chép liên kết bài viết vào bộ nhớ tạm!'),
                      duration: Duration(seconds: 2),
                    ),
                  );
                },
              ),
            ],
          ),
          bottomNavigationBar: _buildStickyBottomBar(post, isOwner),
          body: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Slider ảnh với PageView + InteractiveViewer
                if (hasImages) ...[
                  SizedBox(
                    height: 280,
                    child: Stack(
                      children: [
                        PageView.builder(
                          itemCount: post.images.length,
                          onPageChanged: (index) => setState(() => _currentImageIndex = index),
                          itemBuilder: (context, index) {
                            final imgUrl = post.images[index].url;
                            return InteractiveViewer(
                              panEnabled: true,
                              minScale: 1.0,
                              maxScale: 3.0,
                              child: CachedNetworkImage(
                                imageUrl: imgUrl,
                                fit: BoxFit.cover,
                                width: double.infinity,
                                placeholder: (_, __) => Container(color: Colors.grey.shade200),
                                errorWidget: (_, __, ___) => const Center(
                                  child: Icon(Icons.broken_image, size: 48, color: Colors.grey),
                                ),
                              ),
                            );
                          },
                        ),
                        // Indicator vị trí ảnh
                        if (post.images.length > 1)
                          Positioned(
                            bottom: 12,
                            right: 16,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.6),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '${_currentImageIndex + 1}/${post.images.length}',
                                style: const TextStyle(color: Colors.white, fontSize: 12),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ] else
                  Container(
                    height: 180,
                    width: double.infinity,
                    color: Colors.grey.shade100,
                    child: Center(
                      child: Icon(
                        isLost ? Icons.search : Icons.inventory_2_outlined,
                        size: 64,
                        color: Colors.grey.shade300,
                      ),
                    ),
                  ),

                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Badge Loại tin + Trạng thái
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: isLost ? AppColors.lost : AppColors.found,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              isLost ? 'BÁO MẤT ĐỒ' : 'NHẶT ĐƯỢC ĐỒ',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (post.isResolved)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.resolved,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'ĐÃ TRAO TRẢ',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Tiêu đề bài đăng
                      Text(
                        post.title,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Thời gian đăng
                      Text(
                        'Đăng ngày ${DateFormat('HH:mm - dd/MM/yyyy').format(post.createdAt)}',
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: 16),
                      const Divider(),
                      const SizedBox(height: 12),

                      // Thông tin chi tiết: Danh mục, Địa điểm, Thời gian xảy ra
                      _buildDetailRow(
                        title: 'Danh mục',
                        value: post.category.name,
                      ),
                      const SizedBox(height: 12),
                      _buildDetailRow(
                        title: 'Địa điểm',
                        value: post.location.name,
                      ),
                      const SizedBox(height: 12),
                      _buildDetailRow(
                        title: 'Thời gian xảy ra',
                        value: DateFormat('HH:mm, dd/MM/yyyy').format(post.eventTime),
                      ),

                      if (post.storageNote != null && post.storageNote!.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _buildDetailRow(
                          title: 'Nơi cất giữ hiện tại',
                          value: post.storageNote!,
                        ),
                      ],

                      const SizedBox(height: 16),
                      const Divider(),
                      const SizedBox(height: 12),

                      // Mô tả chi tiết
                      const Text(
                        'Mô tả chi tiết',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        post.description,
                        style: const TextStyle(fontSize: 14, height: 1.5, color: AppColors.textPrimary),
                      ),

                      // Đặc điểm bí mật (nếu là chủ bài hoặc admin)
                      if (post.secretDetails != null) ...[
                        const SizedBox(height: 20),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.amber.shade300),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.visibility_off_outlined, size: 18, color: Colors.amber),
                                  SizedBox(width: 6),
                                  Text(
                                    'Đặc điểm bí mật (Chỉ bạn và Admin thấy):',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                post.secretDetails!,
                                style: const TextStyle(fontSize: 13, color: Colors.black87),
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 20),
                      const Divider(),
                      const SizedBox(height: 16),

                      // Người đăng tin
                      const Text(
                        'Người đăng tin',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: AppColors.primary.withOpacity(0.15),
                            backgroundImage: post.author.avatarUrl != null
                                ? CachedNetworkImageProvider(post.author.avatarUrl!)
                                : null,
                            child: post.author.avatarUrl == null
                                ? Text(
                                    post.author.fullName.isNotEmpty
                                        ? post.author.fullName[0].toUpperCase()
                                        : 'U',
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primary,
                                    ),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        post.author.fullName,
                                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (post.author.reputationScore > 0) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFFBEB),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: const Color(0xFFFDE68A)),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.stars_rounded, size: 14, color: Color(0xFFD97706)),
                                            const SizedBox(width: 3),
                                            Text(
                                              '${post.author.reputationScore} điểm uy tín',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFFB45309),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  post.author.reputationScore >= 10
                                      ? 'Người tốt việc tốt • Sinh viên Cao Thắng'
                                      : 'Sinh viên Cao Thắng',
                                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          if (post.contactPhone != null && post.contactPhone!.isNotEmpty)
                            IconButton.filled(
                              icon: const Icon(Icons.phone),
                              style: IconButton.styleFrom(backgroundColor: AppColors.primary),
                              onPressed: () => _makePhoneCall(post.contactPhone!),
                            ),
                        ],
                      ),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailRow({
    required String title,
    required String value,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
      ],
    );
  }

  Widget? _buildStickyBottomBar(PostModel post, bool isOwner) {
    final currentUser = ref.watch(authNotifierProvider).user;
    if (currentUser?.role == 'admin') {
      return null;
    }

    if (post.isResolved) {
      return Container(
        padding: const EdgeInsets.all(16),
        color: Colors.grey.shade100,
        child: const Center(
          child: Text(
            'Món đồ này đã được trao trả thành công',
            style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.textSecondary),
          ),
        ),
      );
    }

    if (post.status == 'resolved') {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: Colors.grey.shade200,
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Center(
            child: Text(
              'MÓN ĐỒ ĐÃ ĐƯỢC TRAO TRẢ',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
            ),
          ),
        ),
      );
    }

    if (isOwner) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 8,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.delete_outline, color: AppColors.error),
                label: const Text('Xóa tin', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.error),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: () => _confirmDeletePost(post),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton.icon(
                icon: const Icon(Icons.edit),
                label: const Text('Sửa tin'),
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                onPressed: () async {
                  final result = await context.push('/post/${post.id}/edit', extra: post);
                  if (result == true || mounted) {
                    ref.invalidate(postDetailProvider(post.id));
                  }
                },
              ),
            ),
          ],
        ),
      );
    } else {
      // Người xem khác
      if (post.isFound) {
        // Tin Nhặt được: Nút gửi yêu cầu nhận đồ (Claim) hoặc hiển thị trạng thái đã gửi
        if (post.hasClaimed) {
          final isAccepted = post.myClaimStatus == 'accepted';
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  blurRadius: 8,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              decoration: BoxDecoration(
                color: isAccepted ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isAccepted ? AppColors.success.withOpacity(0.5) : const Color(0xFFFDE68A),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    isAccepted ? Icons.check_circle : Icons.hourglass_top_rounded,
                    color: isAccepted ? AppColors.success : const Color(0xFFD97706),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      isAccepted
                          ? 'Yêu cầu nhận đồ đã được chấp nhận'
                          : 'Đã gửi yêu cầu nhận lại đồ (Đang chờ duyệt)',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: isAccepted ? AppColors.success : const Color(0xFFB45309),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.08),
                blurRadius: 8,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: ElevatedButton(
            onPressed: () async {
              if (currentUser == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: const Text('Vui lòng đăng nhập để gửi yêu cầu nhận lại đồ'),
                    action: SnackBarAction(
                      label: 'Đăng nhập',
                      textColor: Colors.amber,
                      onPressed: () => context.push('/auth'),
                    ),
                  ),
                );
                return;
              }
              final result = await context.push('/claim/new/${post.id}');
              if (result == true || mounted) {
                ref.invalidate(postDetailProvider(post.id));
              }
            },
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              backgroundColor: AppColors.secondary,
            ),
            child: const Text(
              'Gửi yêu cầu nhận lại đồ',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
            ),
          ),
        );
      } else {
        // Tin Báo mất: Nút liên hệ người mất
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.08),
                blurRadius: 8,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: ElevatedButton.icon(
            icon: const Icon(Icons.phone, color: Colors.white),
            label: const Text(
              'Gọi cho người báo mất',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
            ),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              backgroundColor: AppColors.primary,
            ),
            onPressed: () {
              if (post.contactPhone != null && post.contactPhone!.isNotEmpty) {
                _makePhoneCall(post.contactPhone!);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Người đăng chưa để lại số điện thoại')),
                );
              }
            },
          ),
        );
      }
    }
  }
}
