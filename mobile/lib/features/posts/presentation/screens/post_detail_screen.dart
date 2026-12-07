import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/errors/result.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../auth/presentation/auth_notifier.dart';
import '../../domain/post_model.dart';
import '../posts_notifier.dart';

final postDetailProvider =
    FutureProvider.autoDispose.family<PostModel, int>((ref, postId) async {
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
  bool? _hasReported;
  final Set<int> _reportedCommentIds = {};

  List<CommentModel> _comments = [];
  bool _loadingComments = false;
  final _commentController = TextEditingController();
  bool _submittingComment = false;

  @override
  void initState() {
    super.initState();
    _loadComments(widget.postId);
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _loadComments(int postId) async {
    setState(() => _loadingComments = true);
    final res = await ref.read(postsRepositoryProvider).getComments(postId);
    if (!mounted) return;
    res.when(
      success: (data) => setState(() {
        _comments = data;
        _reportedCommentIds
          ..clear()
          ..addAll(data
              .where((comment) => comment.hasReported)
              .map((comment) => comment.id));
        _loadingComments = false;
      }),
      failure: (_) => setState(() => _loadingComments = false),
    );
  }

  Future<void> _sendComment(int postId) async {
    final text = _commentController.text.trim();
    if (text.isEmpty || _submittingComment) return;

    final currentUser = ref.read(authNotifierProvider).user;
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Vui lòng đăng nhập để gửi bình luận'),
          action: SnackBarAction(
              label: 'Đăng nhập', onPressed: () => context.push('/auth')),
        ),
      );
      return;
    }

    setState(() => _submittingComment = true);
    final res =
        await ref.read(postsRepositoryProvider).createComment(postId, text);
    if (!mounted) return;
    setState(() => _submittingComment = false);

    res.when(
      success: (newComment) {
        _commentController.clear();
        setState(() {
          _comments.add(newComment);
        });
      },
      failure: (err) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Lỗi gửi bình luận: ${err.message}'),
              backgroundColor: AppColors.error),
        );
      },
    );
  }

  Future<void> _deleteComment(int postId, int commentId) async {
    final res = await ref
        .read(postsRepositoryProvider)
        .deleteComment(postId, commentId);
    if (!mounted) return;
    res.when(
      success: (_) {
        setState(() {
          _comments.removeWhere((c) => c.id == commentId);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Đã xóa bình luận'),
              backgroundColor: AppColors.success),
        );
      },
      failure: (err) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Lỗi xóa bình luận: ${err.message}'),
              backgroundColor: AppColors.error),
        );
      },
    );
  }

  void _confirmClosePost(PostModel post) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đóng bài viết',
            style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text(
          'Bạn có chắc chắn muốn đóng tin này? Sau khi đóng, bài viết sẽ không nhận thêm yêu cầu nhận đồ nữa.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            onPressed: () async {
              Navigator.pop(ctx);
              final res =
                  await ref.read(postsRepositoryProvider).closePost(post.id);
              if (!mounted) return;
              res.when(
                success: (_) {
                  ref.invalidate(postDetailProvider(post.id));
                  showDialog(
                    context: context,
                    builder: (dCtx) => AlertDialog(
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                      title: const Row(
                        children: [
                          Icon(Icons.check_circle, color: AppColors.success),
                          SizedBox(width: 8),
                          Text('Đóng tin thành công',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 18)),
                        ],
                      ),
                      content: const Text(
                        'Bài viết của bạn đã được đóng và sẽ không nhận thêm yêu cầu nào nữa.',
                        style: TextStyle(fontSize: 14),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dCtx),
                          child: const Text('Ở lại xem bài'),
                        ),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.arrow_back, size: 18),
                          label: const Text('Trở về',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white)),
                          style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary),
                          onPressed: () {
                            Navigator.pop(dCtx);
                            if (context.canPop()) {
                              context.pop(true);
                            } else {
                              context.go('/home');
                            }
                          },
                        ),
                      ],
                    ),
                  );
                },
                failure: (err) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text('Lỗi đóng tin: ${err.message}'),
                        backgroundColor: AppColors.error),
                  );
                },
              );
            },
            child: const Text('Xác nhận đóng',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showReportDialog({
    required String title,
    required Future<Result<String>> Function(String reason, String? detail)
        onSubmit,
    VoidCallback? onReported,
  }) {
    final currentUser = ref.read(authNotifierProvider).user;
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Vui lòng đăng nhập để báo cáo vi phạm'),
          action: SnackBarAction(
              label: 'Đăng nhập', onPressed: () => context.push('/auth')),
        ),
      );
      return;
    }

    String selectedReason = 'spam';
    String? detailError;
    bool isSubmitting = false;
    final detailController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(title,
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Chọn lý do báo cáo:',
                    style: TextStyle(
                        fontSize: 13, color: AppColors.textSecondary)),
                const SizedBox(height: 8),
                RadioListTile<String>(
                  value: 'spam',
                  groupValue: selectedReason,
                  title: const Text('Nội dung rác, quảng cáo (Spam)',
                      style: TextStyle(fontSize: 13)),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  onChanged: (v) => setDialogState(() {
                    selectedReason = v!;
                    detailError = null;
                  }),
                ),
                RadioListTile<String>(
                  value: 'scam',
                  groupValue: selectedReason,
                  title: const Text('Lừa đảo, gian lận thông tin (Scam)',
                      style: TextStyle(fontSize: 13)),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  onChanged: (v) => setDialogState(() {
                    selectedReason = v!;
                    detailError = null;
                  }),
                ),
                RadioListTile<String>(
                  value: 'sensitive',
                  groupValue: selectedReason,
                  title: const Text('Nội dung phản cảm, nhạy cảm',
                      style: TextStyle(fontSize: 13)),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  onChanged: (v) => setDialogState(() {
                    selectedReason = v!;
                    detailError = null;
                  }),
                ),
                RadioListTile<String>(
                  value: 'other',
                  groupValue: selectedReason,
                  title: const Text('Lý do khác...',
                      style: TextStyle(fontSize: 13)),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  onChanged: (v) => setDialogState(() => selectedReason = v!),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: detailController,
                  onChanged: (_) {
                    if (detailError != null) {
                      setDialogState(() => detailError = null);
                    }
                  },
                  decoration: InputDecoration(
                    hintText: selectedReason == 'other'
                        ? 'Vui lòng mô tả chi tiết vi phạm (bắt buộc)...'
                        : 'Mô tả chi tiết vi phạm (không bắt buộc)...',
                    errorText: detailError,
                    border: const OutlineInputBorder(),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                  maxLines: 2,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
              onPressed: isSubmitting
                  ? null
                  : () async {
                      final detailText = detailController.text.trim();
                      if (selectedReason == 'other' && detailText.isEmpty) {
                        setDialogState(
                          () => detailError =
                              'Vui lòng nhập mô tả chi tiết khi chọn "Lý do khác"',
                        );
                        return;
                      }
                      setDialogState(() => isSubmitting = true);
                      final res = await onSubmit(
                        selectedReason,
                        detailText.isNotEmpty ? detailText : null,
                      );
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                      }
                      if (!mounted) return;
                      res.when(
                        success: (msg) {
                          onReported?.call();
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(
                                content: Text(msg),
                                backgroundColor: AppColors.success),
                          );
                        },
                        failure: (err) {
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(
                                content: Text('Lỗi: ${err.message}'),
                                backgroundColor: AppColors.error),
                          );
                        },
                      );
                    },
              child: isSubmitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Gửi báo cáo',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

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

    final res =
        await ref.read(postsRepositoryProvider).toggleBookmark(widget.postId);
    if (!mounted) return;

    setState(() => _isTogglingBookmark = false);

    res.when(
      success: (serverBookmarked) {
        setState(() => _isBookmarked = serverBookmarked);
        ref.invalidate(myBookmarksProvider);
        ref.invalidate(postDetailProvider(widget.postId));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(serverBookmarked
                ? 'Đã lưu tin vào danh sách yêu thích'
                : 'Đã bỏ lưu tin'),
            duration: const Duration(seconds: 2),
            backgroundColor:
                serverBookmarked ? AppColors.primary : const Color(0xFF475569),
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

  void _confirmDeletePost(PostModel post, {bool isAdmin = false}) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isAdmin ? 'Quản trị viên xóa bài viết' : 'Xác nhận xóa bài viết',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(
          isAdmin
              ? 'Bạn đang thao tác với tư cách Quản trị viên.\n\nBạn có chắc chắn muốn xóa bài viết "${post.title}" khỏi hệ thống? Thao tác này sẽ xóa vĩnh viễn bài đăng và hình ảnh liên quan.'
              : 'Bạn có chắc chắn muốn xóa bài viết "${post.title}"?\n\nHành động này không thể hoàn tác.',
        ),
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
            child: const Text('Xóa bài',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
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
        final isOwner = post.isOwner ||
            (currentUser != null && currentUser.id == post.userId);
        final isAdmin = currentUser?.role == 'admin';
        final canDelete =
            (isOwner || isAdmin) && !post.isResolved && !post.isHandoverPending;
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
              if (canDelete)
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.white),
                  tooltip: isAdmin && !isOwner
                      ? 'Quản trị viên xóa bài'
                      : 'Xóa bài viết',
                  onPressed: () =>
                      _confirmDeletePost(post, isAdmin: isAdmin && !isOwner),
                ),
              if (!isOwner && !isAdmin)
                IconButton(
                  icon: Icon(
                    (_hasReported ?? post.hasReported)
                        ? Icons.flag
                        : Icons.flag_outlined,
                    color: (_hasReported ?? post.hasReported)
                        ? Colors.amber
                        : Colors.white,
                  ),
                  tooltip: (_hasReported ?? post.hasReported)
                      ? 'Bạn đã báo cáo bài viết này'
                      : 'Báo cáo bài viết',
                  onPressed: () {
                    if (_hasReported ?? post.hasReported) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text(
                                'Bạn đã gửi báo cáo cho bài viết này rồi')),
                      );
                      return;
                    }
                    _showReportDialog(
                      title: 'Báo cáo bài viết vi phạm',
                      onSubmit: (reason, detail) => ref
                          .read(postsRepositoryProvider)
                          .reportPost(post.id, reason, detail),
                      onReported: () {
                        if (!mounted) return;
                        setState(() => _hasReported = true);
                        ref.invalidate(postDetailProvider(post.id));
                      },
                    );
                  },
                ),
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
                        (_isBookmarked ?? post.isBookmarked)
                            ? Icons.bookmark
                            : Icons.bookmark_border,
                        color: (_isBookmarked ?? post.isBookmarked)
                            ? Colors.amber
                            : Colors.white,
                      ),
                tooltip: (_isBookmarked ?? post.isBookmarked)
                    ? 'Bỏ lưu tin'
                    : 'Lưu tin',
                onPressed:
                    _isTogglingBookmark ? null : () => _toggleBookmark(post),
              ),
              IconButton(
                icon: const Icon(Icons.share_outlined),
                tooltip: 'Chia sẻ bài viết',
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: Uri.base.toString()));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content:
                          Text('Đã sao chép liên kết bài viết vào bộ nhớ tạm!'),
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
                          onPageChanged: (index) =>
                              setState(() => _currentImageIndex = index),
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
                                placeholder: (_, __) =>
                                    Container(color: Colors.grey.shade200),
                                errorWidget: (_, __, ___) => const Center(
                                  child: Icon(Icons.broken_image,
                                      size: 48, color: Colors.grey),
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
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.6),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '${_currentImageIndex + 1}/${post.images.length}',
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 12),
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
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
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
                          if (post.status == 'pending')
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFD97706),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'CHỜ DUYỆT',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          if (post.status == 'rejected')
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.error,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'BỊ TỪ CHỐI',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          if (post.status == 'archived')
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFF475569),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'ĐÃ LƯU TRỮ',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          if (post.isResolved)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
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
                          if (post.isHandoverPending)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFD97706),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'CHỜ TRAO TRẢ',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          if (post.isClosed)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFF64748B),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'ĐÃ ĐÓNG',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (post.rejectReason != null &&
                          post.rejectReason!.trim().isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFFECACA)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.error_outline,
                                  size: 18, color: AppColors.error),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      post.status == 'rejected'
                                          ? 'Lý do từ chối:'
                                          : 'Thông báo từ hệ thống / Quản trị viên:',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                        color: AppColors.error,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      post.rejectReason!.trim(),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: Color(0xFF991B1B),
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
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
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textSecondary),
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
                        value: DateFormat('HH:mm, dd/MM/yyyy')
                            .format(post.eventTime),
                      ),

                      if (post.storageNote != null &&
                          post.storageNote!.isNotEmpty) ...[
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
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        post.description,
                        style: const TextStyle(
                            fontSize: 14,
                            height: 1.5,
                            color: AppColors.textPrimary),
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
                                  Icon(Icons.visibility_off_outlined,
                                      size: 18, color: Colors.amber),
                                  SizedBox(width: 6),
                                  Text(
                                    'Đặc điểm bí mật (Chỉ người đăng và Admin thấy):',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                post.secretDetails!,
                                style: const TextStyle(
                                    fontSize: 13, color: Colors.black87),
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
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor:
                                AppColors.primary.withOpacity(0.15),
                            backgroundImage: post.author.avatarUrl != null
                                ? CachedNetworkImageProvider(
                                    post.author.avatarUrl!)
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
                                        style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (post.author.reputationScore > 0) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFFBEB),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                              color: const Color(0xFFFDE68A)),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.stars_rounded,
                                                size: 14,
                                                color: Color(0xFFD97706)),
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
                                  style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          if (post.contactPhone != null &&
                              post.contactPhone!.isNotEmpty)
                            IconButton.filled(
                              icon: const Icon(Icons.phone),
                              style: IconButton.styleFrom(
                                  backgroundColor: AppColors.primary),
                              onPressed: () =>
                                  _makePhoneCall(post.contactPhone!),
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      const Divider(),
                      const SizedBox(height: 16),

                      // Phần Bình luận
                      _buildCommentsSection(post, currentUser),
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
        Text(title,
            style:
                const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        const SizedBox(height: 2),
        Text(value,
            style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary)),
      ],
    );
  }

  Widget? _buildStickyBottomBar(PostModel post, bool isOwner) {
    final currentUser = ref.watch(authNotifierProvider).user;
    if (currentUser?.role == 'admin') {
      return null;
    }

    if (post.isResolved || post.status == 'resolved') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
        child: Row(
          children: [
            Expanded(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFA7F3D0)),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.check_circle_outline,
                        size: 18, color: AppColors.success),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'ĐÃ TRAO TRẢ XONG',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: AppColors.success),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            ElevatedButton.icon(
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Trở về',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () {
                if (context.canPop()) {
                  context.pop(true);
                } else {
                  context.go('/home');
                }
              },
            ),
          ],
        ),
      );
    }

    if (post.isHandoverPending) {
      final isMyAccepted = post.myClaimStatus == 'accepted';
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
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFFDE68A)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.hourglass_top_rounded,
                  color: Color(0xFFD97706), size: 22),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  isMyAccepted
                      ? 'Đơn của bạn đã được duyệt!\nVui lòng mang mã nhận đồ và thẻ SV/CCCD đến Phòng CTCT-HSSV để nhận lại đồ.'
                      : 'MÓN ĐỒ ĐANG CHỜ TRAO TRẢ CHO CHỦ NHÂN',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFB45309),
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (post.isClosed) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
        child: Row(
          children: [
            Expanded(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.lock_outline,
                        size: 18, color: Color(0xFF64748B)),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'BÀI VIẾT ĐÃ ĐÓNG',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF64748B)),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            ElevatedButton.icon(
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Trở về',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () {
                if (context.canPop()) {
                  context.pop(true);
                } else {
                  context.go('/home');
                }
              },
            ),
          ],
        ),
      );
    }

    if (post.status == 'archived') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
        child: Row(
          children: [
            Expanded(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.archive_outlined,
                        size: 18, color: Color(0xFF475569)),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'BÀI VIẾT ĐÃ LƯU TRỮ',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF475569)),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            ElevatedButton.icon(
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Trở về',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () {
                if (context.canPop()) {
                  context.pop(true);
                } else {
                  context.go('/home');
                }
              },
            ),
          ],
        ),
      );
    }

    if (isOwner) {
      final canClose = post.status == 'approved';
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
            if (canClose) ...[
              Expanded(
                child: OutlinedButton.icon(
                  icon:
                      const Icon(Icons.lock_outline, color: Color(0xFF64748B)),
                  label: const Text('Đóng tin',
                      style: TextStyle(
                          color: Color(0xFF334155),
                          fontWeight: FontWeight.bold)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () => _confirmClosePost(post),
                ),
              ),
              const SizedBox(width: 12),
            ],

            Expanded(
              child: ElevatedButton.icon(
                icon: const Icon(Icons.edit),
                label: const Text('Sửa tin'),
                style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary),
                onPressed: () async {
                  final result =
                      await context.push('/post/${post.id}/edit', extra: post);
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
                color: isAccepted
                    ? const Color(0xFFECFDF5)
                    : const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isAccepted
                      ? AppColors.success.withOpacity(0.5)
                      : const Color(0xFFFDE68A),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    isAccepted
                        ? Icons.check_circle
                        : Icons.hourglass_top_rounded,
                    color: isAccepted
                        ? AppColors.success
                        : const Color(0xFFD97706),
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
                        color: isAccepted
                            ? AppColors.success
                            : const Color(0xFFB45309),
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
                    content: const Text(
                        'Vui lòng đăng nhập để gửi yêu cầu nhận lại đồ'),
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
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.white),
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
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.white),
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
                  const SnackBar(
                      content: Text('Người đăng chưa để lại số điện thoại')),
                );
              }
            },
          ),
        );
      }
    }
  }

  Widget _buildCommentsSection(PostModel post, dynamic currentUser) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Bình luận (${_comments.length})',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            if (_loadingComments) ...[
              const SizedBox(width: 8),
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),

        // Khung nhập bình luận
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _commentController,
                  minLines: 1,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    hintText: 'Thêm bình luận hoặc manh mối...',
                    hintStyle:
                        TextStyle(fontSize: 13, color: AppColors.textSecondary),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
              IconButton(
                icon: _submittingComment
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: AppColors.primary),
                      )
                    : const Icon(Icons.send_rounded,
                        color: AppColors.primary, size: 20),
                tooltip: 'Gửi bình luận',
                onPressed:
                    _submittingComment ? null : () => _sendComment(post.id),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Danh sách bình luận
        if (_comments.isEmpty && !_loadingComments)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 24),
            alignment: Alignment.center,
            child: const Text(
              'Chưa có bình luận nào. Hãy để lại lời nhắn hoặc manh mối nhé!',
              style: TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                  fontStyle: FontStyle.italic),
              textAlign: TextAlign.center,
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _comments.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final comment = _comments[index];
              final canDelete = currentUser != null &&
                  (currentUser.id == comment.userId ||
                      currentUser.role == 'admin');

              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFF1F5F9)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: AppColors.primary.withOpacity(0.12),
                      backgroundImage: comment.user.avatarUrl != null
                          ? CachedNetworkImageProvider(comment.user.avatarUrl!)
                          : null,
                      child: comment.user.avatarUrl == null
                          ? Text(
                              comment.user.fullName.isNotEmpty
                                  ? comment.user.fullName[0].toUpperCase()
                                  : 'U',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  comment.user.fullName,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (comment.user.reputationScore > 0) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFFBEB),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                        color: const Color(0xFFFDE68A)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.stars_rounded,
                                          size: 11, color: Color(0xFFD97706)),
                                      const SizedBox(width: 2),
                                      Text(
                                        '${comment.user.reputationScore}',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFFB45309),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              const Spacer(),
                              Text(
                                DateFormat('HH:mm dd/MM')
                                    .format(comment.createdAt),
                                style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary),
                              ),
                              if (currentUser?.id != comment.userId &&
                                  currentUser?.role != 'admin') ...[
                                const SizedBox(width: 4),
                                InkWell(
                                  onTap: () {
                                    if (_reportedCommentIds
                                        .contains(comment.id)) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                            content: Text(
                                                'Bạn đã báo cáo bình luận này rồi')),
                                      );
                                      return;
                                    }
                                    _showReportDialog(
                                      title: 'Báo cáo bình luận vi phạm',
                                      onSubmit: (reason, detail) => ref
                                          .read(postsRepositoryProvider)
                                          .reportComment(post.id, comment.id,
                                              reason, detail),
                                      onReported: () => setState(() =>
                                          _reportedCommentIds.add(comment.id)),
                                    );
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.all(2.0),
                                    child: Icon(
                                      _reportedCommentIds.contains(comment.id)
                                          ? Icons.flag
                                          : Icons.flag_outlined,
                                      size: 15,
                                      color: _reportedCommentIds
                                              .contains(comment.id)
                                          ? AppColors.warning
                                          : Colors.grey,
                                    ),
                                  ),
                                ),
                              ],
                              if (canDelete) ...[
                                const SizedBox(width: 4),
                                InkWell(
                                  onTap: () =>
                                      _deleteComment(post.id, comment.id),
                                  child: const Padding(
                                    padding: EdgeInsets.all(2.0),
                                    child: Icon(Icons.delete_outline,
                                        size: 15, color: Colors.grey),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            comment.content,
                            style: const TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}
