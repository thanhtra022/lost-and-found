import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/category_icon_helper.dart';
import '../../../auth/presentation/auth_notifier.dart';
import '../../../../core/errors/app_error.dart';
import 'dart:async';

class AdminPortalScreen extends ConsumerStatefulWidget {
  const AdminPortalScreen({super.key});

  @override
  ConsumerState<AdminPortalScreen> createState() => _AdminPortalScreenState();
}

class _AdminPortalScreenState extends ConsumerState<AdminPortalScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _masterSegment = 0;
  int _claimFilterIndex = 0;
  String? _reportStatusFilter = 'open';
  int _reportTargetSegment = 0; // 0: Bài viết, 1: Bình luận
  int _openReportCount = 0;
  int _pendingPostCount = 0;
  int _openPostReportCount = 0;
  int _openCommentReportCount = 0;
  int _pendingClaimCount = 0;
  Timer? _userSearchDebounce;
  String _userSearchQuery = '';
  String _claimSearchQuery = '';
  final TextEditingController _claimSearchController = TextEditingController();
  Timer? _claimSearchDebounce;
  int _claimPage = 1;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
    _loadOpenReportCount();
    _loadPendingPostCount();
    _loadPendingClaimCount();
  }

  Future<void> _loadOpenReportCount() async {
    try {
      final dio = ref.read(dioClientProvider).dio;
      final res = await Future.wait([
        dio.get('/admin/reports',
            queryParameters: {'status': 'open', 'page': 1, 'limit': 1}),
        dio.get('/admin/comment-reports',
            queryParameters: {'status': 'open', 'page': 1, 'limit': 1}),
      ]);
      if (!mounted) return;
      final postOpen = (res[0].data?['open_count'] as int?) ?? 0;
      final commentOpen = (res[1].data?['open_count'] as int?) ?? 0;

      setState(() {
        _openPostReportCount = postOpen;
        _openCommentReportCount = commentOpen;
        _openReportCount = postOpen + commentOpen;
      });
    } catch (_) {}
  }

  Future<void> _loadPendingPostCount() async {
    try {
      final response = await ref.read(dioClientProvider).dio.get(
        '/admin/posts/pending',
        queryParameters: {'page': 1, 'limit': 1},
      );

      final count = response.data?['total'];
      if (count is! int) {
        throw const FormatException(
          'API /admin/posts/pending không trả về total hợp lệ',
        );
      }

      if (!mounted) return;
      setState(() => _pendingPostCount = count);
    } catch (e) {
      debugPrint('Không thể tải số tin chờ duyệt: $e');
    }
  }

  Future<void> _loadPendingClaimCount() async {
    try {
      final response =
          await ref.read(dioClientProvider).dio.get('/admin/claims/counts');

      final count = response.data?['pending'];
      if (count is! int) {
        throw const FormatException(
          'API /admin/claims/counts không trả về pending hợp lệ',
        );
      }

      if (!mounted) return;
      setState(() => _pendingClaimCount = count);
    } catch (e) {
      debugPrint('Không thể tải số yêu cầu trao trả chờ đối chiếu: $e');
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _userSearchDebounce?.cancel();
    _claimSearchDebounce?.cancel();
    _claimSearchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authNotifierProvider).user;
    if (user == null || user.role != 'admin') {
      return Scaffold(
        appBar: AppBar(title: const Text('Admin Portal')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.admin_panel_settings_outlined,
                    size: 64, color: AppColors.error),
                const SizedBox(height: 16),
                const Text(
                  'Yêu cầu đăng nhập Quản trị viên',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Phiên làm việc đã hết hạn hoặc bạn chưa đăng nhập tài khoản Admin.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  icon: const Icon(Icons.login),
                  label: const Text('Đăng nhập tài khoản Admin'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 12),
                  ),
                  onPressed: () => context.go('/auth'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Admin Portal',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.primary,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Làm mới dữ liệu',
            onPressed: () {
              _loadOpenReportCount();
              _loadPendingPostCount();
              _loadPendingClaimCount();
              setState(() {});
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          padding: EdgeInsets.zero,
          labelColor: AppColors.primary,
          unselectedLabelColor: const Color(0xFF64748B),
          indicatorColor: AppColors.primary,
          indicatorWeight: 3,
          labelStyle:
              const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          tabs: [
            Tab(
              icon: _pendingPostCount > 0
                  ? Badge(
                      label: Text(
                        '$_pendingPostCount',
                        style: const TextStyle(fontSize: 10),
                      ),
                      backgroundColor: AppColors.error,
                      child: const Icon(Icons.rate_review_outlined),
                    )
                  : const Icon(Icons.rate_review_outlined),
              text: _pendingPostCount > 0
                  ? 'Duyệt tin ($_pendingPostCount)'
                  : 'Duyệt tin',
            ),
            Tab(
              icon: _openReportCount > 0
                  ? Badge(
                      label: Text('$_openReportCount',
                          style: const TextStyle(fontSize: 10)),
                      backgroundColor: AppColors.error,
                      child: const Icon(Icons.flag_outlined),
                    )
                  : const Icon(Icons.flag_outlined),
              text: _openReportCount > 0
                  ? 'Tin vi phạm ($_openReportCount)'
                  : 'Tin vi phạm',
            ),
            Tab(
              icon: _pendingClaimCount > 0
                  ? Badge(
                      label: Text('$_pendingClaimCount',
                          style: const TextStyle(fontSize: 10)),
                      backgroundColor: AppColors.error,
                      child: const Icon(Icons.handshake_outlined),
                    )
                  : const Icon(Icons.handshake_outlined),
              text: _pendingClaimCount > 0
                  ? 'Yêu cầu trao trả ($_pendingClaimCount)'
                  : 'Yêu cầu trao trả',
            ),
            const Tab(icon: Icon(Icons.people_outline), text: 'Tài khoản'),
            const Tab(
                icon: Icon(Icons.category_outlined), text: 'Danh mục & Vị trí'),
            const Tab(icon: Icon(Icons.bar_chart_outlined), text: 'Thống kê'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildPendingPostsTab(),
          _buildReportsTab(),
          _buildClaimsTab(),
          _buildUsersTab(),
          _buildMasterDataTab(),
          _buildStatisticsTab(),
        ],
      ),
    );
  }

  Widget _buildTabError(String title, dynamic error, VoidCallback onRetry) {
    final errStr = error.toString();
    final is401 = errStr.contains('401');

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              is401 ? Icons.lock_clock_outlined : Icons.cloud_off_outlined,
              size: 54,
              color: is401 ? Colors.orange : AppColors.error,
            ),
            const SizedBox(height: 12),
            Text(
              is401 ? 'Phiên làm việc đã hết hạn' : title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 6),
            Text(
              is401
                  ? 'Phiên đăng nhập quản trị viên đã hết hạn. Vui lòng đăng nhập lại để tiếp tục.'
                  : 'Không thể kết nối đến máy chủ: $errStr',
              textAlign: TextAlign.center,
              style:
                  const TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              icon: Icon(is401 ? Icons.login : Icons.refresh),
              label: Text(is401 ? 'Đăng nhập lại' : 'Thử lại'),
              style: ElevatedButton.styleFrom(
                backgroundColor: is401 ? AppColors.primary : null,
                foregroundColor: is401 ? Colors.white : null,
              ),
              onPressed: () {
                if (is401) {
                  context.go('/auth');
                } else {
                  onRetry();
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPendingPostsTab() {
    return Column(
      children: [
        _buildLifecycleBanner(),
        Expanded(
          child: FutureBuilder(
            future: ref.read(dioClientProvider).dio.get('/admin/posts/pending'),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return _buildTabError('Lỗi tải danh sách chờ duyệt',
                    snapshot.error, () => setState(() {}));
              }
              final data = snapshot.data?.data;
              final items = (data?['items'] as List<dynamic>?) ?? [];
              if (items.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.check_circle_outline,
                          size: 64,
                          color: AppColors.success.withValues(alpha: 0.7)),
                      const SizedBox(height: 12),
                      const Text(
                        'Tất cả bài viết đã được kiểm duyệt!',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Hiện không có bài viết nào đang chờ duyệt',
                        style: TextStyle(
                            fontSize: 13, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                );
              }

              return ListView.builder(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final item = items[index];
                  final postId = item['id'] as int;
                  final isLost = item['type'] == 'lost';
                  final title =
                      (item['title'] as String?) ?? 'Tin không tiêu đề';
                  final desc = (item['description'] as String?) ?? '';
                  final category = item['category'] as Map<String, dynamic>?;
                  final categoryName =
                      (category?['name'] as String?) ?? 'Chưa phân loại';
                  final categoryIcon = category?['icon'] as String?;
                  final location = item['location'] as Map<String, dynamic>?;
                  final locationName =
                      (location?['name'] as String?) ?? 'Chưa rõ vị trí';
                  final author = item['author'] as Map<String, dynamic>?;
                  final authorName =
                      (author?['full_name'] as String?) ?? 'Người dùng';
                  final images = (item['images'] as List<dynamic>?) ?? [];
                  final firstImage =
                      images.isNotEmpty ? (images[0]['url'] as String?) : null;
                  final contactPhone =
                      (item['contact_phone'] as String?)?.trim();
                  final reportCount = (item['report_count'] as int?) ?? 0;
                  final createdAtStr = item['created_at'] as String?;

                  String formattedTime = '';
                  if (createdAtStr != null) {
                    try {
                      final dt = DateTime.parse(createdAtStr).toLocal();
                      formattedTime = DateFormat('dd/MM HH:mm').format(dt);
                    } catch (_) {}
                  }

                  return Card(
                    margin: const EdgeInsets.only(bottom: 14),
                    elevation: 1.5,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                          color: AppColors.border.withValues(alpha: 0.6)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Header: Type badge + Category + Time
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isLost
                                      ? AppColors.lost.withValues(alpha: 0.12)
                                      : AppColors.found.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  isLost ? 'MẤT ĐỒ' : 'NHẶT ĐƯỢC',
                                  style: TextStyle(
                                    color: isLost
                                        ? AppColors.lost
                                        : AppColors.found,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                              if (reportCount > 0) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(
                                    color:
                                        AppColors.error.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.flag,
                                          size: 12, color: AppColors.error),
                                      const SizedBox(width: 3),
                                      Text(
                                        'Bị báo cáo ($reportCount)',
                                        style: const TextStyle(
                                          color: AppColors.error,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(width: 8),
                              Icon(CategoryIconHelper.getIcon(categoryIcon),
                                  size: 14, color: AppColors.textSecondary),
                              const SizedBox(width: 4),
                              Text(
                                categoryName,
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.textSecondary),
                              ),
                              const Spacer(),
                              if (formattedTime.isNotEmpty)
                                Text(
                                  formattedTime,
                                  style: const TextStyle(
                                      fontSize: 11, color: AppColors.textMuted),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Main Content: Thumbnail + Info
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Image Thumbnail with count badge
                              Stack(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Container(
                                      width: 84,
                                      height: 84,
                                      color: const Color(0xFFF1F5F9),
                                      child: (firstImage != null &&
                                              firstImage.isNotEmpty)
                                          ? CachedNetworkImage(
                                              imageUrl: firstImage,
                                              width: 84,
                                              height: 84,
                                              fit: BoxFit.cover,
                                              placeholder: (_, __) =>
                                                  const Center(
                                                child: SizedBox(
                                                  width: 20,
                                                  height: 20,
                                                  child:
                                                      CircularProgressIndicator(
                                                          strokeWidth: 2),
                                                ),
                                              ),
                                              errorWidget: (_, __, ___) =>
                                                  const Icon(
                                                Icons.broken_image_outlined,
                                                color: Color(0xFF94A3B8),
                                              ),
                                            )
                                          : const Icon(
                                              Icons
                                                  .image_not_supported_outlined,
                                              color: Color(0xFF94A3B8),
                                              size: 32,
                                            ),
                                    ),
                                  ),
                                  if (images.length > 1)
                                    Positioned(
                                      bottom: 4,
                                      right: 4,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 5, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.black
                                              .withValues(alpha: 0.65),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          '+${images.length - 1}',
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(width: 12),

                              // Post info
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      title,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                          color: AppColors.textPrimary),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      desc,
                                      style: const TextStyle(
                                          fontSize: 13,
                                          color: AppColors.textSecondary,
                                          height: 1.3),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        const Icon(Icons.person_outline,
                                            size: 14, color: AppColors.primary),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            authorName,
                                            style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: AppColors.textPrimary),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (contactPhone != null &&
                                            contactPhone.isNotEmpty) ...[
                                          const SizedBox(width: 6),
                                          const Icon(Icons.phone_outlined,
                                              size: 13,
                                              color: AppColors.textMuted),
                                          const SizedBox(width: 2),
                                          Text(
                                            contactPhone,
                                            style: const TextStyle(
                                                fontSize: 12,
                                                color: AppColors.textSecondary),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        const Icon(Icons.location_on_outlined,
                                            size: 14,
                                            color: AppColors.secondary),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            locationName,
                                            style: const TextStyle(
                                                fontSize: 12,
                                                color: AppColors.textSecondary),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          const Divider(height: 1),
                          const SizedBox(height: 10),

                          // Actions Row
                          Row(
                            children: [
                              TextButton.icon(
                                onPressed: () => context.push('/post/$postId'),
                                icon: const Icon(Icons.visibility_outlined,
                                    size: 16),
                                label: const Text('Xem chi tiết',
                                    style: TextStyle(fontSize: 13)),
                                style: TextButton.styleFrom(
                                  foregroundColor: AppColors.primary,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 6),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ),
                              const Spacer(),
                              OutlinedButton(
                                onPressed: () =>
                                    _showRejectDialog(postId, title),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.error,
                                  side:
                                      const BorderSide(color: AppColors.error),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 8),
                                  visualDensity: VisualDensity.compact,
                                ),
                                child: const Text('Từ chối',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w600)),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton(
                                onPressed: () => _confirmApprove(postId, title),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.success,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 8),
                                  visualDensity: VisualDensity.compact,
                                ),
                                child: const Text('Phê duyệt',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildLifecycleBanner() {
    return FutureBuilder(
      future: ref.read(dioClientProvider).dio.get('/admin/posts/lifecycle'),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        final stats = snapshot.data?.data as Map<String, dynamic>?;
        final archivable = (stats?['archivable_count'] as int?) ?? 0;
        final archivedTotal = (stats?['archived_total'] as int?) ?? 0;
        final purgeable = (stats?['purgeable_count'] as int?) ?? 0;
        if (archivable == 0 && purgeable == 0 && archivedTotal == 0) {
          return const SizedBox.shrink();
        }
        return Container(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.cleaning_services_outlined,
                      size: 18, color: AppColors.primary),
                  const SizedBox(width: 6),
                  const Text(
                    'Dọn dẹp tin quá hạn',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: AppColors.primary),
                  ),
                  const Spacer(),
                  Text(
                    'Đang lưu trữ: $archivedTotal',
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.textSecondary),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.archive_outlined, size: 15),
                    label: Text('Lưu trữ tin cũ ($archivable)',
                        style: const TextStyle(fontSize: 12)),
                    onPressed: archivable == 0
                        ? null
                        : () => _runLifecycleAction(
                              endpoint: '/admin/posts/archive-stale',
                              confirmTitle: 'Lưu trữ tin quá hạn',
                              confirmMessage:
                                  'Chuyển $archivable tin quá hạn (Mất > 30 ngày, Nhặt > 90 ngày) sang Lưu trữ? Tin sẽ ẩn khỏi bảng tin nhưng chủ bài vẫn thấy và có thể mở lại.',
                            ),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.delete_sweep_outlined,
                        size: 15, color: AppColors.error),
                    label: Text(
                      'Xóa vĩnh viễn + Cloudinary ($purgeable)',
                      style:
                          const TextStyle(fontSize: 12, color: AppColors.error),
                    ),
                    style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.error)),
                    onPressed: purgeable == 0
                        ? null
                        : () => _runLifecycleAction(
                              endpoint: '/admin/posts/purge-expired',
                              confirmTitle: 'Xóa vĩnh viễn tin quá 180 ngày',
                              confirmMessage:
                                  'Xóa vĩnh viễn $purgeable bài viết cũ (đã lưu trữ/đóng/từ chối > 180 ngày) và dọn toàn bộ ảnh trên Cloudinary? Thao tác này không thể hoàn tác.',
                              isDestructive: true,
                            ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _runLifecycleAction({
    required String endpoint,
    required String confirmTitle,
    required String confirmMessage,
    bool isDestructive = false,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(confirmTitle,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: Text(confirmMessage, style: const TextStyle(fontSize: 13)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor:
                    isDestructive ? AppColors.error : AppColors.primary),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xác nhận',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final res = await ref.read(dioClientProvider).dio.post(endpoint);
      if (!mounted) return;
      final msg = (res.data?['message'] as String?) ?? 'Đã hoàn tất dọn dẹp';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: AppColors.success),
      );
      setState(() {});
    } catch (e) {
      if (!mounted) return;
      String errMsg = 'Lỗi xử lý dọn dẹp';
      if (e is DioException && e.response?.data is Map) {
        errMsg = (e.response?.data['error']?['message'] as String?) ?? errMsg;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errMsg), backgroundColor: AppColors.error),
      );
    }
  }

  Widget _buildClaimFilterChip(int index, String label, {Color? activeColor}) {
    final isSelected = _claimFilterIndex == index;
    final color = activeColor ?? AppColors.primary;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          color: isSelected ? Colors.white : AppColors.textPrimary,
        ),
      ),
      selected: isSelected,
      selectedColor: color,
      checkmarkColor: Colors.white,
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _claimFilterIndex = index;
            _claimPage = 1;
          });
        }
      },
    );
  }

  Widget _buildClaimsTab() {
    String? selectedStatus;
    if (_claimFilterIndex == 1) {
      selectedStatus = 'pending';
    } else if (_claimFilterIndex == 2) {
      selectedStatus = 'accepted';
    } else if (_claimFilterIndex == 3) {
      selectedStatus = 'completed';
    } else if (_claimFilterIndex == 4) {
      selectedStatus = 'rejected';
    }
    return FutureBuilder(
      future: ref.read(dioClientProvider).dio.get(
        '/admin/claims',
        queryParameters: {
          if (_claimSearchQuery.isNotEmpty) 'q': _claimSearchQuery,
          if (selectedStatus != null) 'status': selectedStatus,
          'page': _claimPage,
          'limit': 20,
        },
      ),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _buildTabError('Lỗi tải danh sách yêu cầu nhận đồ',
              snapshot.error, () => setState(() {}));
        }
        final pageData = snapshot.data?.data as Map<String, dynamic>?;
        final rawList = (pageData?['items'] as List<dynamic>?) ?? [];
        final total = (pageData?['total'] as int?) ?? 0;

        final filteredList = rawList.where((c) {
          final s = c['status'] as String? ?? 'pending';
          if (_claimFilterIndex == 1) return s == 'pending';
          if (_claimFilterIndex == 2) return s == 'accepted';
          if (_claimFilterIndex == 3)
            return s == 'completed' || s == 'resolved';
          if (_claimFilterIndex == 4) return s == 'rejected';
          return true;
        }).toList();

        final hasFilter =
            _claimSearchQuery.isNotEmpty || selectedStatus != null;

        return Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: Colors.white,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildClaimFilterChip(0, 'Tất cả'),
                    _buildClaimFilterChip(1, 'Chờ đối chiếu',
                        activeColor: const Color(0xFFD97706)),
                    _buildClaimFilterChip(2, 'Chờ trao trả',
                        activeColor: const Color(0xFF2563EB)),
                    _buildClaimFilterChip(3, 'Đã trao trả',
                        activeColor: AppColors.success),
                    _buildClaimFilterChip(4, 'Đã từ chối',
                        activeColor: AppColors.error),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _claimSearchController,
                decoration: const InputDecoration(
                  hintText: 'Tìm theo mã yêu cầu, tên tin hoặc người yêu cầu',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) {
                  _claimSearchDebounce?.cancel();
                  _claimSearchDebounce = Timer(
                    const Duration(milliseconds: 300),
                    () {
                      if (!mounted) return;
                      setState(() {
                        _claimSearchQuery = value.trim();
                        _claimPage = 1;
                      });
                    },
                  );
                },
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: filteredList.isEmpty
                  ? Center(
                      child: Text(
                        hasFilter
                            ? 'Không tìm thấy yêu cầu phù hợp'
                            : 'Chưa có yêu cầu nhận đồ nào',
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: filteredList.length,
                      itemBuilder: (context, index) {
                        final item = filteredList[index];
                        final claimId = item['id'];
                        final displayNumber = filteredList.length - index;
                        final postId = item['post_id'];
                        final desc =
                            (item['description'] as String?)?.trim() ?? '';
                        final status = (item['status'] as String?) ?? 'pending';
                        final createdAtStr = item['created_at'] as String?;

                        final adminNote = item['admin_note'] as String?;
                        final evidenceImages =
                            (item['evidence_images'] as List<dynamic>?) ?? [];

                        String formattedTime = '';
                        if (createdAtStr != null) {
                          try {
                            final dt = DateTime.parse(createdAtStr).toLocal();
                            formattedTime =
                                DateFormat('dd/MM HH:mm').format(dt);
                          } catch (_) {}
                        }

                        // Claimant info
                        final claimant =
                            item['claimant'] as Map<String, dynamic>?;
                        final claimantName =
                            (claimant?['full_name'] as String?)?.trim() ??
                                'Người dùng';
                        final claimantEmail =
                            (claimant?['email'] as String?)?.trim() ?? '';
                        final claimantPhone =
                            (claimant?['phone'] as String?)?.trim();
                        final claimantCode =
                            (claimant?['user_code'] as String?)?.trim();
                        final claimantDept =
                            (claimant?['department'] as String?)?.trim();
                        final claimantAvatar =
                            (claimant?['avatar_url'] as String?)?.trim();

                        // Post info
                        final post = item['post'] as Map<String, dynamic>?;
                        final postTitle = (post?['title'] as String?)?.trim() ??
                            'Bài đăng #$postId';
                        final postCategory =
                            post?['category']?['name'] as String? ?? 'Chung';
                        final postLocation =
                            post?['location']?['name'] as String? ??
                                'Chưa rõ vị trí';
                        final postAuthorName =
                            (post?['author']?['full_name'] as String?)
                                    ?.trim() ??
                                '';
                        final postImages =
                            (post?['images'] as List<dynamic>?) ?? [];
                        final postFirstImage = postImages.isNotEmpty
                            ? (postImages[0]['url'] as String?)
                            : null;

                        // Status Chip config
                        String statusLabel = 'CHỜ ĐỐI CHIẾU';
                        Color statusColor = const Color(0xFFD97706);
                        Color statusBg = const Color(0xFFFFFBEB);
                        if (status == 'accepted') {
                          statusLabel = 'CHỜ TRAO TRẢ';
                          statusColor = const Color(0xFF2563EB);
                          statusBg = const Color(0xFFEFF6FF);
                        } else if (status == 'completed' ||
                            status == 'resolved') {
                          statusLabel = 'ĐÃ TRAO TRẢ';
                          statusColor = AppColors.success;
                          statusBg = const Color(0xFFECFDF5);
                        } else if (status == 'rejected') {
                          statusLabel = 'ĐÃ TỪ CHỐI';
                          statusColor = AppColors.error;
                          statusBg = const Color(0xFFFEF2F2);
                        } else if (status == 'cancelled') {
                          statusLabel = 'ĐÃ HỦY';
                          statusColor = const Color(0xFF64748B);
                          statusBg = const Color(0xFFF1F5F9);
                        }

                        return Card(
                          margin: const EdgeInsets.only(bottom: 16),
                          elevation: 1.5,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                                color: AppColors.border.withValues(alpha: 0.6)),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Header: Mã đơn + Thời gian + Status Chip
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppColors.primary
                                            .withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        'Yêu cầu #$displayNumber',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                            color: AppColors.primary),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    if (formattedTime.isNotEmpty)
                                      Text(
                                        formattedTime,
                                        style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.textMuted),
                                      ),
                                    const Spacer(),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: statusBg,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                            color: statusColor.withValues(
                                                alpha: 0.3)),
                                      ),
                                      child: Text(
                                        statusLabel,
                                        style: TextStyle(
                                            color: statusColor,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 11),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),

                                // Linked Post Item Box
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                        color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Container(
                                          width: 52,
                                          height: 52,
                                          color: const Color(0xFFE2E8F0),
                                          child: (postFirstImage != null &&
                                                  postFirstImage.isNotEmpty)
                                              ? CachedNetworkImage(
                                                  imageUrl: postFirstImage,
                                                  fit: BoxFit.cover,
                                                  errorWidget: (_, __, ___) =>
                                                      const Icon(
                                                    Icons.broken_image_outlined,
                                                    size: 22,
                                                    color: Color(0xFF94A3B8),
                                                  ),
                                                )
                                              : const Icon(
                                                  Icons.inventory_2_outlined,
                                                  size: 24,
                                                  color: Color(0xFF94A3B8),
                                                ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              postTitle,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 13,
                                                  color: AppColors.textPrimary),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '$postCategory • $postLocation',
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  color:
                                                      AppColors.textSecondary),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            if (postAuthorName.isNotEmpty) ...[
                                              const SizedBox(height: 2),
                                              Text(
                                                'Người nhặt đăng tin: $postAuthorName',
                                                style: const TextStyle(
                                                    fontSize: 11,
                                                    color: AppColors.textMuted),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),

                                // Claimant Box (Người yêu cầu nhận đồ)
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                        color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Row(
                                        children: [
                                          Icon(Icons.person_pin_circle_outlined,
                                              size: 15,
                                              color: AppColors.primary),
                                          SizedBox(width: 4),
                                          Text(
                                            'Người yêu cầu nhận lại:',
                                            style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12,
                                                color: AppColors.primary),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 16,
                                            backgroundColor: AppColors.primary
                                                .withValues(alpha: 0.1),
                                            backgroundImage: (claimantAvatar !=
                                                        null &&
                                                    claimantAvatar.isNotEmpty)
                                                ? CachedNetworkImageProvider(
                                                    claimantAvatar)
                                                : null,
                                            child: (claimantAvatar == null ||
                                                    claimantAvatar.isEmpty)
                                                ? Text(
                                                    claimantName.isNotEmpty
                                                        ? claimantName[0]
                                                            .toUpperCase()
                                                        : '?',
                                                    style: const TextStyle(
                                                        fontSize: 12,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        color:
                                                            AppColors.primary),
                                                  )
                                                : null,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  claimantName,
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 13,
                                                      color: AppColors
                                                          .textPrimary),
                                                ),
                                                if (claimantCode != null &&
                                                    claimantCode.isNotEmpty)
                                                  Text(
                                                    'MSSV/Mã CB: $claimantCode${claimantDept != null && claimantDept.isNotEmpty ? ' • $claimantDept' : ''}',
                                                    style: const TextStyle(
                                                        fontSize: 12,
                                                        color: AppColors
                                                            .textSecondary),
                                                  ),
                                                Text(
                                                  '${claimantPhone != null && claimantPhone.isNotEmpty ? 'SĐT: $claimantPhone • ' : ''}$claimantEmail',
                                                  style: const TextStyle(
                                                      fontSize: 11,
                                                      color:
                                                          AppColors.textMuted),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),

                                // Evidence description Box
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFFBEB),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                        color: const Color(0xFFFDE68A)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Row(
                                        children: [
                                          Icon(Icons.verified_user_outlined,
                                              size: 14,
                                              color: Color(0xFFD97706)),
                                          SizedBox(width: 5),
                                          Text(
                                            'Minh chứng nhận đồ:',
                                            style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12,
                                                color: Color(0xFFB45309)),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        desc.isNotEmpty
                                            ? desc
                                            : '(Không có mô tả chi tiết)',
                                        style: const TextStyle(
                                            fontSize: 13,
                                            color: Color(0xFF78350F),
                                            height: 1.3),
                                      ),
                                      if (evidenceImages.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 6,
                                          children: evidenceImages.map((img) {
                                            final imgUrl =
                                                img['url'] as String? ?? '';
                                            return ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              child: CachedNetworkImage(
                                                imageUrl: imgUrl,
                                                width: 44,
                                                height: 44,
                                                fit: BoxFit.cover,
                                                errorWidget: (_, __, ___) =>
                                                    const Icon(
                                                        Icons.broken_image,
                                                        size: 20),
                                              ),
                                            );
                                          }).toList(),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),

                                // If Accepted -> Show secret handover code

                                // Admin note if exists
                                if (adminNote != null &&
                                    adminNote.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    'Ghi chú Admin: $adminNote',
                                    style: const TextStyle(
                                        fontSize: 11,
                                        fontStyle: FontStyle.italic,
                                        color: AppColors.textSecondary),
                                  ),
                                ],

                                const SizedBox(height: 12),
                                const Divider(height: 1),
                                const SizedBox(height: 8),

                                // Actions Row (Wrap để chống tràn trên màn hình nhỏ)
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (postId != null)
                                      TextButton.icon(
                                        onPressed: () =>
                                            context.push('/post/$postId'),
                                        icon: const Icon(
                                            Icons.visibility_outlined,
                                            size: 15),
                                        label: const Text('Xem tin gốc',
                                            style: TextStyle(fontSize: 12)),
                                        style: TextButton.styleFrom(
                                          foregroundColor: AppColors.primary,
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 4),
                                          visualDensity: VisualDensity.compact,
                                        ),
                                      )
                                    else
                                      const SizedBox.shrink(),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (status == 'pending') ...[
                                          OutlinedButton(
                                            onPressed: () =>
                                                _showRejectClaimDialog(
                                                    claimId, claimantName),
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: AppColors.error,
                                              side: const BorderSide(
                                                  color: AppColors.error),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 6),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                            child: const Text('Từ chối',
                                                style: TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                    fontSize: 12)),
                                          ),
                                          const SizedBox(width: 8),
                                          ElevatedButton.icon(
                                            onPressed: () =>
                                                _confirmAcceptClaim(claimId,
                                                    postTitle, claimantName),
                                            icon: const Icon(
                                                Icons.check_circle_outline,
                                                size: 15,
                                                color: Colors.white),
                                            label: const Text(
                                              'Duyệt minh chứng',
                                              style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.white,
                                                  fontSize: 12),
                                            ),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  const Color(0xFF2563EB),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 6),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                          ),
                                        ] else if (status == 'accepted') ...[
                                          OutlinedButton(
                                            onPressed: () =>
                                                _confirmCancelHandover(claimId,
                                                    postTitle, claimantName),
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor:
                                                  const Color(0xFF64748B),
                                              side: const BorderSide(
                                                  color: Color(0xFFCBD5E1)),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 6),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                            child: const Text('Hủy duyệt',
                                                style: TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                    fontSize: 12)),
                                          ),
                                          const SizedBox(width: 8),
                                          ElevatedButton.icon(
                                            onPressed: () =>
                                                _showConfirmHandoverDialog(
                                              claimId,
                                              postTitle,
                                              claimantName,
                                            ),
                                            icon: const Icon(
                                                Icons.handshake_outlined,
                                                size: 15,
                                                color: Colors.white),
                                            label: const Text(
                                              'Xác nhận trao đồ',
                                              style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.white,
                                                  fontSize: 12),
                                            ),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  AppColors.success,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 6),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                          ),
                                        ] else if (status == 'completed' ||
                                            status == 'resolved' ||
                                            status == 'rejected' ||
                                            status == 'cancelled') ...[
                                          OutlinedButton.icon(
                                            onPressed: () =>
                                                _confirmDeleteClaim(
                                              claimId as int,
                                              postTitle,
                                              isLastItemOnPage:
                                                  filteredList.length == 1,
                                            ),
                                            icon: const Icon(
                                              Icons.delete_outline,
                                              size: 15,
                                              color: AppColors.error,
                                            ),
                                            label: const Text(
                                              'Xóa yêu cầu',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 12,
                                                color: AppColors.error,
                                              ),
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: AppColors.error,
                                              side: const BorderSide(
                                                color: AppColors.error,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 6,
                                              ),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            if (total > 20)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text('Trang $_claimPage / ${(total / 20).ceil()}'),
                    IconButton(
                      tooltip: 'Trang trước',
                      onPressed: _claimPage > 1
                          ? () => setState(() => _claimPage--)
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    IconButton(
                      tooltip: 'Trang sau',
                      onPressed: _claimPage * 20 < total
                          ? () => setState(() => _claimPage++)
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildUsersTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Tìm theo tên, email hoặc MSSV',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (value) {
              _userSearchDebounce?.cancel();
              _userSearchDebounce = Timer(
                const Duration(milliseconds: 350),
                () {
                  if (!mounted) return;
                  setState(() => _userSearchQuery = value.trim());
                },
              );
            },
          ),
        ),
        Expanded(
          child: FutureBuilder(
            future: ref.read(dioClientProvider).dio.get(
              '/admin/users',
              queryParameters: {
                'q': _userSearchQuery,
                'page': 1,
                'limit': 50,
              },
            ),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return _buildTabError('Lỗi tải danh sách người dùng',
                    snapshot.error, () => setState(() {}));
              }
              final rawUsers = (snapshot.data?.data as List<dynamic>?) ?? [];
              final users =
                  rawUsers.where((u) => u['role'] != 'admin').toList();

              if (users.isEmpty) {
                return const Center(
                  child: Text(
                    'Không có tài khoản người dùng nào',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                );
              }

              return ListView.separated(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                itemCount: users.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final u = users[index];
                  final userId = u['id'];
                  final name = (u['full_name'] as String?) ?? '';
                  final email = (u['email'] as String?) ?? '';
                  final avatarUrl = (u['avatar_url'] as String?)?.trim();
                  final userCode = (u['user_code'] as String?)?.trim();
                  final department = (u['department'] as String?)?.trim();
                  final repScore = (u['reputation_score'] as int?) ?? 0;
                  final isActive = (u['is_active'] as bool?) ?? true;

                  return ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                    leading: CircleAvatar(
                      radius: 22,
                      backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                      backgroundImage:
                          (avatarUrl != null && avatarUrl.isNotEmpty)
                              ? CachedNetworkImageProvider(avatarUrl)
                              : null,
                      child: (avatarUrl == null || avatarUrl.isEmpty)
                          ? Text(
                              name.isNotEmpty ? name[0].toUpperCase() : '?',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primary),
                            )
                          : null,
                    ),
                    title: Text(
                      name.isNotEmpty ? name : 'Người dùng',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 2),
                        Text(
                          email,
                          style: const TextStyle(
                              fontSize: 13, color: AppColors.textSecondary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (userCode != null && userCode.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'MSSV: $userCode${department != null && department.isNotEmpty ? ' • $department' : ''}',
                            style: TextStyle(
                                fontSize: 12, color: Colors.grey.shade600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFBEB),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFFDE68A)),
                          ),
                          child: Text(
                            '⭐ $repScore điểm',
                            style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFB45309)),
                          ),
                        ),
                      ],
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isActive ? 'Hoạt động' : 'Đã khóa',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color:
                                isActive ? AppColors.success : AppColors.error,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Switch(
                          value: isActive,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          activeThumbColor: AppColors.primary,
                          onChanged: (val) => _toggleUserActive(userId),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _reviewPost(int postId, String decision,
      [String? reason]) async {
    try {
      await ref.read(dioClientProvider).dio.patch(
        '/admin/posts/$postId/review',
        data: {
          'decision': decision,
          'reason': decision == 'reject'
              ? (reason?.trim().isNotEmpty == true
                  ? reason!.trim()
                  : 'Không phù hợp quy định trường')
              : null,
        },
      );

      await _loadPendingPostCount();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(decision == 'approve'
                ? 'Đã phê duyệt bài viết #$postId thành công'
                : 'Đã từ chối bài viết #$postId'),
            backgroundColor:
                decision == 'approve' ? AppColors.success : AppColors.error,
          ),
        );
        setState(() {});
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Lỗi xử lý bài viết: $e'),
              backgroundColor: AppColors.error),
        );
      }
    }
  }

  void _confirmDeletePostAdmin(int postId, String title) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quản trị viên xóa bài viết',
            style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text(
            'Bạn có chắc chắn muốn xóa bài viết "$title" khỏi hệ thống?\n\nThao tác này sẽ xóa vĩnh viễn bài đăng và ảnh liên quan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () {
              Navigator.pop(ctx);
              _deletePostAdmin(postId);
            },
            child: const Text('Xóa bài',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _deletePostAdmin(int postId) async {
    try {
      await ref.read(dioClientProvider).dio.delete('/admin/posts/$postId');
      await _loadPendingPostCount();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Đã xóa bài viết #$postId thành công'),
            backgroundColor: AppColors.success,
          ),
        );
        setState(() {});
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Lỗi xóa bài viết: $e'),
              backgroundColor: AppColors.error),
        );
      }
    }
  }

  void _confirmApprove(int postId, String title) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận phê duyệt',
            style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text(
            'Bạn có chắc chắn muốn phê duyệt bài viết "$title" để hiển thị công khai lên bảng tin?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
            onPressed: () {
              Navigator.pop(ctx);
              _reviewPost(postId, 'approve');
            },
            child: const Text('Phê duyệt',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showRejectDialog(int postId, String title) {
    final reasonController = TextEditingController();
    final quickReasons = [
      'Ảnh mờ / không phải ảnh thực tế',
      'Thiếu thông tin nhận diện',
      'Vi phạm quy định / Spam',
      'Thông tin sai lệch',
    ];
    String selectedReason = quickReasons.first;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Từ chối duyệt bài viết',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Bài viết: "$title"',
                    style: const TextStyle(
                        fontSize: 13, color: AppColors.textSecondary)),
                const SizedBox(height: 12),
                const Text('Lý do từ chối:',
                    style:
                        TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ...quickReasons.map((r) {
                      final isSelected = selectedReason == r;
                      return ChoiceChip(
                        label: Text(
                          r,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: isSelected
                                ? Colors.white
                                : AppColors.textPrimary,
                          ),
                        ),
                        selected: isSelected,
                        selectedColor: AppColors.error,
                        checkmarkColor: Colors.white,
                        onSelected: (selected) {
                          if (selected)
                            setDialogState(() => selectedReason = r);
                        },
                      );
                    }),
                    ChoiceChip(
                      label: Text(
                        'Lý do khác...',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: selectedReason == 'khac'
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: selectedReason == 'khac'
                              ? Colors.white
                              : AppColors.textPrimary,
                        ),
                      ),
                      selected: selectedReason == 'khac',
                      selectedColor: AppColors.error,
                      checkmarkColor: Colors.white,
                      onSelected: (selected) {
                        if (selected)
                          setDialogState(() => selectedReason = 'khac');
                      },
                    ),
                  ],
                ),
                if (selectedReason == 'khac')
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: TextField(
                      controller: reasonController,
                      decoration: const InputDecoration(
                        hintText: 'Nhập lý do cụ thể gửi tới người đăng...',
                        border: OutlineInputBorder(),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      ),
                      maxLines: 2,
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
              onPressed: () {
                final reason = selectedReason == 'khac'
                    ? (reasonController.text.trim().isNotEmpty
                        ? reasonController.text.trim()
                        : 'Không phù hợp quy định')
                    : selectedReason;
                Navigator.pop(ctx);
                _reviewPost(postId, 'reject', reason);
              },
              child: const Text('Xác nhận từ chối',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmAcceptClaim(int claimId, String postTitle, String claimantName) {
    final noteController =
        TextEditingController(text: 'Minh chứng hợp lệ, đã duyệt cho nhận đồ');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Duyệt minh chứng nhận đồ',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                'Xác nhận duyệt minh chứng của $claimantName cho bài "$postTitle"?'),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFBFDBFE)),
              ),
              child: const Text(
                '• Trạng thái chuyển sang: [CHỜ TRAO TRẢ]\n• Hệ thống cấp mã nhận đồ bí mật gửi cho sinh viên qua thông báo\n• Sinh viên sẽ mang mã và thẻ SV đến nhận đồ tại quầy.',
                style: TextStyle(
                    fontSize: 12, color: Color(0xFF1E40AF), height: 1.4),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteController,
              decoration: const InputDecoration(
                labelText: 'Ghi chú duyệt minh chứng',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              maxLines: 2,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB)),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                final res = await ref.read(dioClientProvider).dio.patch(
                  '/admin/claims/$claimId/accept',
                  data: {'admin_note': noteController.text.trim()},
                );

                if (mounted) {
                  showDialog(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('Đã duyệt minh chứng!',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF2563EB))),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                              'Đã chuyển bài viết sang trạng thái [CHỜ TRAO TRẢ].'),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(8),
                              border:
                                  Border.all(color: const Color(0xFF93C5FD)),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.key, color: Color(0xFF2563EB)),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'Mã nhận đồ đã được gửi cho người yêu cầu.',
                                    softWrap: true,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                              'Sinh viên đã nhận được thông báo kèm mã để đến quầy nhận đồ.'),
                        ],
                      ),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(c),
                            child: const Text('Đóng')),
                      ],
                    ),
                  );
                  setState(() {});
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text('Lỗi duyệt minh chứng: $e'),
                        backgroundColor: AppColors.error),
                  );
                }
              }
            },
            child: const Text('Duyệt & Cấp mã',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showConfirmHandoverDialog(
    int claimId,
    String postTitle,
    String claimantName,
  ) {
    final codeController = TextEditingController();
    final noteController = TextEditingController(
        text: 'Đã nhận đồ trực tiếp tại quầy, đối chiếu thẻ SV hợp lệ');
    String? errorMessage;
    bool isSubmitting = false;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: const Text('Xác nhận trao trả tại quầy',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Sinh viên $claimantName nhận món đồ "$postTitle".'),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFA7F3D0)),
                  ),
                  child: const Text(
                    '• Đối chiếu mã 6 số do sinh viên cung cấp\n• Hoàn tất chuyển bài viết sang [ĐÃ TRAO TRẢ]\n• Tự động cộng +10 điểm uy tín cho người nhặt.',
                    style: TextStyle(
                        fontSize: 12, color: Color(0xFF065F46), height: 1.4),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: codeController,
                  enabled: !isSubmitting,
                  onChanged: (_) {
                    if (errorMessage != null) {
                      setDialogState(() => errorMessage = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: 'Mã nhận đồ bí mật (6 số)*',
                    hintText: 'Nhập mã đối chiếu...',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.key, color: AppColors.success),
                    isDense: true,
                    errorText: errorMessage,
                    errorMaxLines: 2,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteController,
                  enabled: !isSubmitting,
                  decoration: const InputDecoration(
                    labelText: 'Ghi chú bàn giao',
                    border: OutlineInputBorder(),
                    isDense: true,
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
              style:
                  ElevatedButton.styleFrom(backgroundColor: AppColors.success),
              onPressed: isSubmitting
                  ? null
                  : () async {
                      final inputCode = codeController.text.trim();
                      if (inputCode.isEmpty) {
                        setDialogState(() {
                          errorMessage =
                              'Vui lòng nhập mã nhận đồ để đối chiếu';
                        });
                        return;
                      }
                      setDialogState(() {
                        isSubmitting = true;
                        errorMessage = null;
                      });
                      try {
                        await ref.read(dioClientProvider).dio.patch(
                          '/admin/claims/$claimId/confirm-handover',
                          data: {
                            'handover_code': inputCode,
                            'admin_note': noteController.text.trim(),
                          },
                        );
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                        }
                        if (mounted) {
                          showDialog(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: const Text('Hoàn tất trao trả!',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.success)),
                              content: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      'Đã trao trả món đồ "$postTitle" cho $claimantName thành công!'),
                                  const SizedBox(height: 12),
                                  const Text(
                                      '• Trạng thái bài viết: ĐÃ TRAO TRẢ\n• Điểm uy tín người nhặt: +10 điểm'),
                                ],
                              ),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(c),
                                    child: const Text('Đóng')),
                              ],
                            ),
                          );
                          setState(() {});
                        }
                      } on DioException catch (e) {
                        if (dialogCtx.mounted) {
                          setDialogState(() {
                            isSubmitting = false;
                            errorMessage = AppError.fromDioException(e).message;
                          });
                        }
                      } catch (e) {
                        if (dialogCtx.mounted) {
                          setDialogState(() {
                            isSubmitting = false;
                            errorMessage =
                                'Có lỗi khi xác nhận trao trả. Vui lòng thử lại.';
                          });
                        }
                      }
                    },
              child: isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Xác nhận trao đồ',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmCancelHandover(
      int claimId, String postTitle, String claimantName) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hủy duyệt trao trả',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        content: Text(
          'Bạn có chắc chắn muốn hủy duyệt yêu cầu của $claimantName cho bài "$postTitle"?\n\nBài viết sẽ quay lại danh sách tiếp nhận yêu cầu để những người khác có thể nhận lại.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ref.read(dioClientProvider).dio.patch(
                  '/admin/claims/$claimId/cancel-handover',
                  data: {
                    'admin_note':
                        'Hủy duyệt do quá hạn nhận đồ hoặc thông tin không khớp'
                  },
                );
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Đã hủy duyệt và mở lại bài viết'),
                        backgroundColor: AppColors.success),
                  );
                  setState(() {});
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text('Lỗi hủy duyệt: $e'),
                        backgroundColor: AppColors.error),
                  );
                }
              }
            },
            child: const Text('Hủy duyệt',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showRejectClaimDialog(int claimId, String claimantName) {
    final reasonController = TextEditingController();
    final quickReasons = [
      'Minh chứng không trùng khớp với vật phẩm',
      'Không chứng minh được quyền sở hữu',
      'Đặc điểm nhận dạng sai lệch',
      'Sinh viên không đến đối chiếu tại quầy',
    ];
    String selectedReason = quickReasons.first;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Từ chối yêu cầu của $claimantName',
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Chọn lý do từ chối yêu cầu nhận đồ:',
                    style: TextStyle(
                        fontSize: 13, color: AppColors.textSecondary)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ...quickReasons.map((r) => ChoiceChip(
                          label: Text(
                            r,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: selectedReason == r
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: selectedReason == r
                                  ? Colors.white
                                  : AppColors.textPrimary,
                            ),
                          ),
                          selected: selectedReason == r,
                          selectedColor: AppColors.error,
                          checkmarkColor: Colors.white,
                          onSelected: (selected) {
                            if (selected)
                              setDialogState(() => selectedReason = r);
                          },
                        )),
                    ChoiceChip(
                      label: Text(
                        'Lý do khác...',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: selectedReason == 'khac'
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: selectedReason == 'khac'
                              ? Colors.white
                              : AppColors.textPrimary,
                        ),
                      ),
                      selected: selectedReason == 'khac',
                      selectedColor: AppColors.error,
                      checkmarkColor: Colors.white,
                      onSelected: (selected) {
                        if (selected)
                          setDialogState(() => selectedReason = 'khac');
                      },
                    ),
                  ],
                ),
                if (selectedReason == 'khac')
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TextField(
                      controller: reasonController,
                      decoration: const InputDecoration(
                        hintText: 'Nhập lý do cụ thể gửi tới người nhận...',
                        border: OutlineInputBorder(),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      ),
                      maxLines: 2,
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
              onPressed: () {
                final reason = selectedReason == 'khac'
                    ? (reasonController.text.trim().isNotEmpty
                        ? reasonController.text.trim()
                        : 'Minh chứng không hợp lệ')
                    : selectedReason;
                Navigator.pop(ctx);
                _rejectClaim(claimId, reason);
              },
              child: const Text('Xác nhận từ chối',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _rejectClaim(int claimId, String reason) async {
    try {
      await ref.read(dioClientProvider).dio.patch(
        '/admin/claims/$claimId/reject',
        data: {'admin_note': reason},
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Đã từ chối yêu cầu nhận đồ #$claimId'),
            backgroundColor: AppColors.error,
          ),
        );
        setState(() {});
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Lỗi từ chối yêu cầu: $e'),
              backgroundColor: AppColors.error),
        );
      }
    }
  }

  Future<void> _toggleUserActive(int userId) async {
    try {
      await ref
          .read(dioClientProvider)
          .dio
          .patch('/admin/users/$userId/toggle-active');
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  Widget _buildMasterDataTab() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          color: Colors.white,
          child: Row(
            children: [
              Expanded(
                child: SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(
                        value: 0,
                        label: Text('Danh mục'),
                        icon: Icon(Icons.category_outlined)),
                    ButtonSegment(
                        value: 1,
                        label: Text('Địa điểm'),
                        icon: Icon(Icons.place_outlined)),
                  ],
                  selected: {_masterSegment},
                  onSelectionChanged: (set) =>
                      setState(() => _masterSegment = set.first),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                icon: const Icon(Icons.add, size: 18),
                label: Text(_masterSegment == 0 ? 'Thêm mục' : 'Thêm vị trí'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                onPressed: () {
                  if (_masterSegment == 0) {
                    _showCategoryDialog();
                  } else {
                    _showLocationDialog();
                  }
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: _masterSegment == 0
              ? _buildCategoriesList()
              : _buildLocationsList(),
        ),
      ],
    );
  }

  Widget _buildCategoriesList() {
    return FutureBuilder(
      future: ref.read(dioClientProvider).dio.get('/categories'),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Lỗi tải danh mục: ${snapshot.error}'));
        }
        final list = (snapshot.data?.data as List<dynamic>?) ?? [];
        if (list.isEmpty) {
          return const Center(child: Text('Chưa có danh mục nào'));
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final cat = list[index];
            final id = cat['id'];
            final name = cat['name'] ?? '';
            final icon = cat['icon'] ?? 'folder';

            return Card(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                  child: Icon(CategoryIconHelper.getIcon(icon),
                      color: AppColors.primary),
                ),
                title: Text(name,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                    'Biểu tượng: ${CategoryIconHelper.getLabel(icon)}',
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textSecondary)),
                trailing: Row(
                  mainAxisSize: minAxisSize(),
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, color: Colors.blue),
                      tooltip: 'Sửa',
                      onPressed: () =>
                          _showCategoryDialog(id: id, name: name, icon: icon),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      tooltip: 'Xóa',
                      onPressed: () => _deleteCategory(id, name),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildLocationsList() {
    return FutureBuilder(
      future: ref.read(dioClientProvider).dio.get('/locations'),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Lỗi tải địa điểm: ${snapshot.error}'));
        }
        final list = (snapshot.data?.data as List<dynamic>?) ?? [];
        if (list.isEmpty) {
          return const Center(child: Text('Chưa có địa điểm nào'));
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final loc = list[index];
            final id = loc['id'];
            final name = loc['name'] ?? '';
            final desc = loc['description'] ?? 'Khuôn viên trường';

            return Card(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.orange.withValues(alpha: 0.1),
                  child: const Icon(Icons.place, color: Colors.orange),
                ),
                title: Text(name,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(desc, style: const TextStyle(fontSize: 12)),
                trailing: Row(
                  mainAxisSize: minAxisSize(),
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, color: Colors.blue),
                      tooltip: 'Sửa',
                      onPressed: () => _showLocationDialog(
                          id: id, name: name, description: loc['description']),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      tooltip: 'Xóa',
                      onPressed: () => _deleteLocation(id, name),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  MainAxisSize minAxisSize() => MainAxisSize.min;

  void _showCategoryDialog({int? id, String? name, String? icon}) {
    final nameCtrl = TextEditingController(text: name ?? '');
    String selectedIcon = icon ?? 'folder';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(id == null ? 'Thêm Danh mục mới' : 'Sửa Danh mục'),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Tên danh mục',
                      hintText: 'Ví dụ: Tai nghe, Căn cước công dân...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('Chọn biểu tượng đại diện:',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  const SizedBox(height: 8),
                  Container(
                    height: 200,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(10),
                      color: Colors.grey.shade50,
                    ),
                    padding: const EdgeInsets.all(8),
                    child: GridView.builder(
                      shrinkWrap: true,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 1.0,
                      ),
                      itemCount: CategoryIconHelper.options.length,
                      itemBuilder: (context, idx) {
                        final opt = CategoryIconHelper.options[idx];
                        final isSelected =
                            selectedIcon.toLowerCase() == opt.key.toLowerCase();
                        return InkWell(
                          onTap: () =>
                              setDialogState(() => selectedIcon = opt.key),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            decoration: BoxDecoration(
                              color:
                                  isSelected ? AppColors.primary : Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isSelected
                                    ? AppColors.primary
                                    : Colors.grey.shade300,
                                width: isSelected ? 2 : 1,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  opt.icon,
                                  size: 24,
                                  color: isSelected
                                      ? Colors.white
                                      : AppColors.primary,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  opt.label,
                                  style: TextStyle(
                                    fontSize: 9,
                                    color: isSelected
                                        ? Colors.white
                                        : AppColors.textPrimary,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Đang chọn: ${CategoryIconHelper.getLabel(selectedIcon)}',
                    style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
            ElevatedButton(
              onPressed: () async {
                final newName = nameCtrl.text.trim();
                if (newName.isEmpty) return;
                Navigator.pop(ctx);
                try {
                  if (id == null) {
                    await ref
                        .read(dioClientProvider)
                        .dio
                        .post('/admin/categories', data: {
                      'name': newName,
                      'icon': selectedIcon,
                    });
                  } else {
                    await ref
                        .read(dioClientProvider)
                        .dio
                        .patch('/admin/categories/$id', data: {
                      'name': newName,
                      'icon': selectedIcon,
                    });
                  }
                  setState(() {});
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text('Lỗi: $e')));
                  }
                }
              },
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
  }

  void _showLocationDialog({int? id, String? name, String? description}) {
    final nameCtrl = TextEditingController(text: name ?? '');
    final descCtrl = TextEditingController(text: description ?? '');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(id == null ? 'Thêm Địa điểm mới' : 'Sửa Địa điểm'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: nameCtrl,
                decoration:
                    const InputDecoration(labelText: 'Tên vị trí/tòa nhà')),
            const SizedBox(height: 12),
            TextField(
                controller: descCtrl,
                decoration: const InputDecoration(labelText: 'Mô tả chi tiết')),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          ElevatedButton(
            onPressed: () async {
              final newName = nameCtrl.text.trim();
              if (newName.isEmpty) return;
              Navigator.pop(ctx);
              try {
                if (id == null) {
                  await ref
                      .read(dioClientProvider)
                      .dio
                      .post('/admin/locations', data: {
                    'name': newName,
                    'description': descCtrl.text.trim(),
                  });
                } else {
                  await ref
                      .read(dioClientProvider)
                      .dio
                      .patch('/admin/locations/$id', data: {
                    'name': newName,
                    'description': descCtrl.text.trim(),
                  });
                }
                setState(() {});
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text('Lỗi: $e')));
                }
              }
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteCategory(int id, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận xóa'),
        content: Text('Bạn có chắc muốn xóa danh mục "$name" không?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await ref.read(dioClientProvider).dio.delete('/admin/categories/$id');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Đã xóa danh mục "$name" thành công!'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      setState(() {});
    } catch (e) {
      if (mounted) {
        String msg = 'Không thể xóa danh mục: $e';
        if (e is DioException) {
          final serverMsg = e.response?.data?['error']?['message'];
          if (serverMsg != null) {
            msg = serverMsg.toString();
          }
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    }
  }

  Future<void> _deleteLocation(int id, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận xóa'),
        content: Text('Bạn có chắc muốn xóa địa điểm "$name" không?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await ref.read(dioClientProvider).dio.delete('/admin/locations/$id');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Đã xóa địa điểm "$name" thành công!'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      setState(() {});
    } catch (e) {
      if (mounted) {
        String msg = 'Không thể xóa địa điểm: $e';
        if (e is DioException) {
          final serverMsg = e.response?.data?['error']?['message'];
          if (serverMsg != null) {
            msg = serverMsg.toString();
          }
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    }
  }

  Widget _buildStatisticsTab() {
    return FutureBuilder(
      future: ref.read(dioClientProvider).dio.get('/admin/statistics'),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _buildTabError(
              'Lỗi nạp thống kê', snapshot.error, () => setState(() {}));
        }
        final stats = snapshot.data?.data as Map<String, dynamic>? ?? {};
        final totalPosts = stats['total_posts'] ?? 0;
        final totalLost = stats['total_lost'] ?? 0;
        final totalFound = stats['total_found'] ?? 0;
        final totalResolved = stats['total_resolved'] ?? 0;
        final totalPending = stats['total_pending'] ?? 0;
        final activePosts = stats['active_posts'] ?? 0;
        final handoverPending = stats['total_handover_pending'] ?? 0;
        final totalUsers = stats['total_users'] ?? 0;
        final totalClaims = stats['total_claims'] ?? 0;
        final resolvedRate = stats['resolved_rate'] ?? 0.0;
        final byStatus = (stats['by_status'] as List<dynamic>?) ?? [];
        final byCategory = (stats['by_category'] as List<dynamic>?) ?? [];
        final byLocation = (stats['by_location'] as List<dynamic>?) ?? [];

        return RefreshIndicator(
          onRefresh: () async => setState(() {}),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Hiện hành',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: AppColors.primary),
                ),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _buildKpiCard(
                      title: 'Đang tìm kiếm',
                      value: '$activePosts',
                      subtitle: 'Trên bảng tin',
                      icon: Icons.search,
                      color: AppColors.primary,
                    ),
                    _buildKpiCard(
                      title: 'Chờ duyệt',
                      value: '$totalPending',
                      subtitle: 'Cần xử lý',
                      icon: Icons.hourglass_top_rounded,
                      color: Colors.orange,
                    ),
                    _buildKpiCard(
                      title: 'Chờ trao trả',
                      value: '$handoverPending',
                      subtitle: 'Chờ nhận đồ',
                      icon: Icons.handshake_outlined,
                      color: const Color(0xFFD97706),
                    ),
                    _buildKpiCard(
                      title: 'Tỷ lệ trao trả',
                      value: '$resolvedRate%',
                      subtitle: '$totalResolved đã trả',
                      icon: Icons.task_alt,
                      color: Colors.green,
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const Text(
                  'Lũy kế',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: AppColors.primary),
                ),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _buildKpiCard(
                      title: 'Tổng bài đăng',
                      value: '$totalPosts',
                      subtitle: 'Mất: $totalLost | Nhặt: $totalFound',
                      icon: Icons.article_outlined,
                      color: Colors.blue,
                    ),
                    _buildKpiCard(
                      title: 'Đã trao trả',
                      value: '$totalResolved',
                      subtitle: 'Đã hoàn tất',
                      icon: Icons.check_circle_outline,
                      color: Colors.teal,
                    ),
                    _buildKpiCard(
                      title: 'Người dùng',
                      value: '$totalUsers',
                      subtitle: 'Tài khoản',
                      icon: Icons.group_outlined,
                      color: Colors.purple,
                    ),
                    _buildKpiCard(
                      title: 'Yêu cầu nhận',
                      value: '$totalClaims',
                      subtitle: 'Đơn đối soát',
                      icon: Icons.assignment_turned_in_outlined,
                      color: Colors.indigo,
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const Text(
                  'Theo trạng thái',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: AppColors.primary),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: byStatus.map((s) {
                    final status = s['status'] ?? '';
                    final count = s['count'] ?? 0;
                    String label;
                    Color color;
                    switch (status) {
                      case 'approved':
                        label = 'Đã duyệt';
                        color = Colors.green;
                        break;
                      case 'pending':
                        label = 'Chờ duyệt';
                        color = Colors.orange;
                        break;
                      case 'handover_pending':
                        label = 'Chờ trao trả';
                        color = const Color(0xFFD97706);
                        break;
                      case 'resolved':
                        label = 'Đã trao trả';
                        color = Colors.blue;
                        break;
                      case 'rejected':
                        label = 'Từ chối';
                        color = Colors.red;
                        break;
                      case 'closed':
                        label = 'Đã đóng';
                        color = Colors.grey;
                        break;
                      default:
                        label = status;
                        color = Colors.grey;
                    }
                    return Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: color.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('$label: ',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, color: color)),
                          Text('$count',
                              style: TextStyle(
                                  fontWeight: FontWeight.w900, color: color)),
                        ],
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Theo danh mục',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: AppColors.primary),
                ),
                const SizedBox(height: 12),
                Card(
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: byCategory.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final item = byCategory[index];
                      final name = item['category_name'] ?? 'Danh mục';
                      final total = item['total_count'] ?? 0;
                      final lost = item['lost_count'] ?? 0;
                      final found = item['found_count'] ?? 0;

                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.blue.shade50,
                          child: const Icon(Icons.category,
                              color: AppColors.primary, size: 20),
                        ),
                        title: Text(name,
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('Báo mất: $lost  •  Nhặt được: $found',
                            style: const TextStyle(fontSize: 12)),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '$total tin',
                            style: TextStyle(
                                color: Colors.blue.shade800,
                                fontWeight: FontWeight.bold,
                                fontSize: 12),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Theo địa điểm',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: AppColors.primary),
                ),
                const SizedBox(height: 12),
                Card(
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: byLocation.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final item = byLocation[index];
                      final name = item['location_name'] ?? 'Địa điểm';
                      final total = item['total_count'] ?? 0;
                      final lost = item['lost_count'] ?? 0;
                      final found = item['found_count'] ?? 0;

                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.orange.shade50,
                          child: const Icon(Icons.place,
                              color: Colors.orange, size: 20),
                        ),
                        title: Text(name,
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('Báo mất: $lost  •  Nhặt được: $found',
                            style: const TextStyle(fontSize: 12)),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '$total tin',
                            style: TextStyle(
                                color: Colors.orange.shade800,
                                fontWeight: FontWeight.bold,
                                fontSize: 12),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                      fontWeight: FontWeight.w500)),
              Icon(icon, color: color, size: 20),
            ],
          ),
          Text(
            value,
            style: TextStyle(
                fontSize: 24, fontWeight: FontWeight.bold, color: color),
          ),
          Text(subtitle,
              style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
        ],
      ),
    );
  }

  String _reportReasonLabel(String reason) {
    switch (reason) {
      case 'spam':
        return 'Spam / Quảng cáo';
      case 'scam':
        return 'Lừa đảo';
      case 'sensitive':
        return 'Nhạy cảm';
      default:
        return 'Khác';
    }
  }

  (String, Color) _reportStatusMeta(String status) {
    switch (status) {
      case 'reviewed':
        return ('Đã xử lý', AppColors.success);
      case 'dismissed':
        return ('Đã bỏ qua', const Color(0xFF64748B));
      default:
        return ('Chờ xử lý', AppColors.warning);
    }
  }

  (String, Color) _postStatusMeta(String status) {
    switch (status) {
      case 'approved':
        return ('Đang hiển thị', AppColors.success);
      case 'pending':
        return ('Chờ duyệt', AppColors.warning);
      case 'rejected':
        return ('Đã bị ẩn', AppColors.error);
      case 'handover_pending':
        return ('Đang trao trả', AppColors.primary);
      case 'resolved':
        return ('Đã trao trả', AppColors.success);
      case 'closed':
        return ('Đã đóng', const Color(0xFF64748B));
      case 'archived':
        return ('Đã lưu trữ', const Color(0xFF64748B));
      default:
        return (status, const Color(0xFF64748B));
    }
  }

  Widget _buildReportsTab() {
    final isCommentMode = _reportTargetSegment == 1;
    final filterOptions = <(String?, String)>[
      ('open', 'Chờ xử lý'),
      if (!isCommentMode) ('reviewed', 'Đã bị ẩn'),
      ('dismissed', 'Đã bỏ qua'),
      (null, 'Tất cả'),
    ];
    final effectiveStatusFilter =
        (isCommentMode && _reportStatusFilter == 'reviewed')
            ? 'open'
            : _reportStatusFilter;
    final endpoint =
        isCommentMode ? '/admin/comment-reports' : '/admin/reports';

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<int>(
                segments: [
                  ButtonSegment<int>(
                    value: 0,
                    icon: const Icon(Icons.article_outlined, size: 16),
                    label: Text(
                      _openPostReportCount > 0
                          ? 'Bài viết ($_openPostReportCount)'
                          : 'Bài viết',
                    ),
                  ),
                  ButtonSegment<int>(
                    value: 1,
                    icon: const Icon(Icons.comment_outlined, size: 16),
                    label: Text(
                      _openCommentReportCount > 0
                          ? 'Bình luận ($_openCommentReportCount)'
                          : 'Bình luận',
                    ),
                  ),
                ],
                selected: {_reportTargetSegment},
                onSelectionChanged: (s) {
                  final nextSegment = s.first;
                  setState(() {
                    _reportTargetSegment = nextSegment;
                    // Nếu đang chọn "Đã bị ẩn" ở Bài viết rồi chuyển sang Bình luận thì quay về "Chờ xử lý"
                    if (nextSegment == 1 && _reportStatusFilter == 'reviewed') {
                      _reportStatusFilter = 'open';
                    }
                  });
                },
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: filterOptions.map((opt) {
                    final selected = effectiveStatusFilter == opt.$1;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(opt.$2),
                        selected: selected,
                        selectedColor:
                            AppColors.primary.withValues(alpha: 0.14),
                        labelStyle: TextStyle(
                          color: selected
                              ? AppColors.primary
                              : const Color(0xFF475569),
                          fontWeight:
                              selected ? FontWeight.bold : FontWeight.w500,
                          fontSize: 12,
                        ),
                        onSelected: (_) =>
                            setState(() => _reportStatusFilter = opt.$1),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: FutureBuilder(
            future: ref.read(dioClientProvider).dio.get(
              endpoint,
              queryParameters: {
                if (effectiveStatusFilter != null)
                  'status': effectiveStatusFilter,
                'page': 1,
                'limit': 50,
              },
            ),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return _buildTabError('Lỗi tải danh sách báo cáo vi phạm',
                    snapshot.error, () => setState(() {}));
              }
              final data = snapshot.data?.data as Map<String, dynamic>?;
              final items = (data?['items'] as List<dynamic>?) ?? [];
              if (items.isEmpty) {
                return RefreshIndicator(
                  onRefresh: () async {
                    await _loadOpenReportCount();
                    if (mounted) setState(() {});
                  },
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      SizedBox(
                        height: 360,
                        child: Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.verified_user_outlined,
                                  size: 64,
                                  color:
                                      AppColors.success.withValues(alpha: 0.7)),
                              const SizedBox(height: 12),
                              Text(
                                isCommentMode
                                    ? 'Không có báo cáo bình luận nào'
                                    : 'Không có báo cáo bài viết nào',
                                style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.textPrimary),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Kéo xuống để làm mới dữ liệu',
                                style: TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              return RefreshIndicator(
                onRefresh: () async {
                  await _loadOpenReportCount();
                  if (mounted) setState(() {});
                },
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index] as Map<String, dynamic>;
                    return isCommentMode
                        ? _buildCommentReportCard(item)
                        : _buildPostReportCard(item);
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPostReportCard(Map<String, dynamic> item) {
    final reportId = item['id'] as int;
    final postId = item['post_id'] as int;
    final reason = (item['reason'] as String?) ?? 'other';
    final detail = (item['detail'] as String?)?.trim();
    final status = (item['status'] as String?) ?? 'open';
    final createdAtStr = item['created_at'] as String?;
    final post = item['post'] as Map<String, dynamic>?;
    final postTitle = (post?['title'] as String?) ?? 'Bài viết #$postId';
    final images = (post?['images'] as List<dynamic>?) ?? [];
    final firstImage = images.isNotEmpty ? (images[0]['url'] as String?) : null;
    final postStatus = (post?['status'] as String?) ?? '';
    final reportCount = (post?['report_count'] as int?) ?? 0;
    final postAuthor = post?['author'] as Map<String, dynamic>?;
    final authorId = postAuthor?['id'] as int?;
    final authorName = (postAuthor?['full_name'] as String?) ?? 'Người đăng';
    final authorActive = (postAuthor?['is_active'] as bool?) ?? true;
    final reporter = item['reporter'] as Map<String, dynamic>?;
    final reporterName = (reporter?['full_name'] as String?) ?? 'Người báo cáo';
    final reporterEmail = (reporter?['email'] as String?) ?? '';

    String formattedTime = '';
    if (createdAtStr != null) {
      try {
        formattedTime = DateFormat('dd/MM HH:mm')
            .format(DateTime.parse(createdAtStr).toLocal());
      } catch (_) {}
    }

    final (statusLabel, statusColor) = _reportStatusMeta(status);
    final (postStatusLabel, postStatusColor) = _postStatusMeta(postStatus);
    final currentAdminId = ref.read(authNotifierProvider).user?.id;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1.5,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.border.withValues(alpha: 0.6)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _buildPillBadge(_reportReasonLabel(reason), AppColors.error),
                _buildPillBadge(statusLabel, statusColor),
                _buildPillBadge(postStatusLabel, postStatusColor),
                if (formattedTime.isNotEmpty)
                  Text(formattedTime,
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.textMuted)),
              ],
            ),
            const SizedBox(height: 10),
            if (firstImage != null && firstImage.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: CachedNetworkImage(
                  imageUrl: firstImage,
                  width: double.infinity,
                  height: 180,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => const SizedBox(
                    height: 180,
                    child: Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                  errorWidget: (_, __, ___) => const SizedBox(
                    height: 180,
                    child: Center(
                      child: Icon(
                        Icons.broken_image_outlined,
                        size: 40,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            InkWell(
              onTap: () => context.push('/post/$postId'),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      postTitle,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Người đăng: $authorName${authorActive ? '' : ' (Đã khóa)'} • Tổng báo cáo: $reportCount',
              style:
                  const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 4),
            Text(
              'Người báo cáo: $reporterName${reporterEmail.isNotEmpty ? ' ($reporterEmail)' : ''}',
              style:
                  const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            if (detail != null && detail.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Text(
                  'Chi tiết: $detail',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textPrimary),
                ),
              ),
            ],
            if (status == 'open') ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text('Bỏ qua'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF475569),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                    ),
                    onPressed: () => _handleReportAction(
                        '/admin/reports/$reportId/handle', 'dismiss'),
                  ),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.visibility_off_outlined,
                        size: 16, color: Colors.white),
                    label: const Text('Ẩn bài viết',
                        style: TextStyle(color: Colors.white)),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.warning),
                    onPressed: () => _promptHideOrDeleteReport(
                      endpoint: '/admin/reports/$reportId/handle',
                      action: 'hide_post',
                      title: 'Ẩn bài viết vi phạm',
                      defaultReason:
                          'Bài viết vi phạm quy định (${_reportReasonLabel(reason)})',
                      confirmLabel: 'Xác nhận ẩn bài',
                      confirmColor: AppColors.warning,
                    ),
                  ),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.delete_forever_outlined,
                        size: 16, color: Colors.white),
                    label: const Text('Xóa bài',
                        style: TextStyle(color: Colors.white)),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.error),
                    onPressed: () => _promptHideOrDeleteReport(
                      endpoint: '/admin/reports/$reportId/handle',
                      action: 'delete_post',
                      title: 'Xóa vĩnh viễn bài viết',
                      defaultReason: 'Vi phạm nghiêm trọng quy định cộng đồng',
                      confirmLabel: 'Xóa bài viết',
                      confirmColor: AppColors.error,
                    ),
                  ),
                  if (authorId != null &&
                      authorId != currentAdminId &&
                      authorActive)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.lock_outline,
                          size: 16, color: AppColors.error),
                      label: const Text('Khóa tài khoản',
                          style: TextStyle(color: AppColors.error)),
                      style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.error)),
                      onPressed: () => _confirmLockAuthor(authorId, authorName),
                    ),
                ],
              ),
            ],
            if (status == 'reviewed' || status == 'dismissed') ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (postStatus == 'rejected')
                    ElevatedButton.icon(
                      icon: const Icon(Icons.visibility_outlined,
                          size: 16, color: Colors.white),
                      label: const Text('Hiện lại bài viết',
                          style: TextStyle(color: Colors.white)),
                      style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.success),
                      onPressed: () => _confirmRestorePost(postId, postTitle),
                    ),
                  if (postStatus != 'rejected')
                    OutlinedButton.icon(
                      icon: const Icon(Icons.delete_outline,
                          size: 16, color: AppColors.error),
                      label: const Text('Xóa khỏi mục',
                          style: TextStyle(color: AppColors.error)),
                      style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.error)),
                      onPressed: () => _confirmDeleteReportRecord(
                        endpoint: '/admin/reports/$reportId',
                        targetLabel: 'bài viết',
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCommentReportCard(Map<String, dynamic> item) {
    final reportId = item['id'] as int;
    final reason = (item['reason'] as String?) ?? 'other';
    final detail = (item['detail'] as String?)?.trim();
    final status = (item['status'] as String?) ?? 'open';
    final createdAtStr = item['created_at'] as String?;
    final comment = item['comment'] as Map<String, dynamic>?;
    final postId = comment?['post_id'] as int?;
    final content = (comment?['content'] as String?) ?? '';
    final commentAuthor = comment?['user'] as Map<String, dynamic>?;
    final authorId = commentAuthor?['id'] as int?;
    final authorName =
        (commentAuthor?['full_name'] as String?) ?? 'Người bình luận';
    final authorActive = (commentAuthor?['is_active'] as bool?) ?? true;
    final reporter = item['reporter'] as Map<String, dynamic>?;
    final reporterName = (reporter?['full_name'] as String?) ?? 'Người báo cáo';

    String formattedTime = '';
    if (createdAtStr != null) {
      try {
        formattedTime = DateFormat('dd/MM HH:mm')
            .format(DateTime.parse(createdAtStr).toLocal());
      } catch (_) {}
    }

    final (statusLabel, statusColor) = _reportStatusMeta(status);
    final currentAdminId = ref.read(authNotifierProvider).user?.id;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1.5,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.border.withValues(alpha: 0.6)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _buildPillBadge(_reportReasonLabel(reason), AppColors.error),
                const SizedBox(width: 6),
                _buildPillBadge(statusLabel, statusColor),
                const Spacer(),
                if (formattedTime.isNotEmpty)
                  Text(formattedTime,
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.textMuted)),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Text(
                '"$content"',
                style: const TextStyle(
                    fontSize: 13,
                    fontStyle: FontStyle.italic,
                    color: AppColors.textPrimary),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Tác giả bình luận: $authorName${authorActive ? '' : ' (Đã khóa)'} • Người báo cáo: $reporterName',
              style:
                  const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            if (detail != null && detail.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('Ghi chú: $detail',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textPrimary)),
            ],
            if (postId != null) ...[
              const SizedBox(height: 6),
              InkWell(
                onTap: () => context.push('/post/$postId'),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Xem bài viết chứa bình luận',
                        style: TextStyle(
                            fontSize: 12,
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600)),
                    SizedBox(width: 4),
                    Icon(Icons.open_in_new, size: 14, color: AppColors.primary),
                  ],
                ),
              ),
            ],
            if (status == 'open') ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text('Bỏ qua'),
                    onPressed: () => _handleReportAction(
                        '/admin/comment-reports/$reportId/handle', 'dismiss'),
                  ),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.delete_forever_outlined,
                        size: 16, color: Colors.white),
                    label: const Text('Xóa bình luận',
                        style: TextStyle(color: Colors.white)),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.error),
                    onPressed: () => _promptHideOrDeleteReport(
                      endpoint: '/admin/comment-reports/$reportId/handle',
                      action: 'delete_comment',
                      title: 'Xóa bình luận vi phạm',
                      defaultReason:
                          'Bình luận vi phạm quy định (${_reportReasonLabel(reason)})',
                      confirmLabel: 'Xóa bình luận',
                      confirmColor: AppColors.error,
                    ),
                  ),
                  if (authorId != null &&
                      authorId != currentAdminId &&
                      authorActive)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.lock_outline,
                          size: 16, color: AppColors.error),
                      label: const Text('Khóa tài khoản',
                          style: TextStyle(color: AppColors.error)),
                      style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.error)),
                      onPressed: () => _confirmLockAuthor(authorId, authorName),
                    ),
                ],
              ),
            ],
            if (status == 'reviewed' || status == 'dismissed') ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.delete_outline,
                        size: 16, color: AppColors.error),
                    label: const Text(
                      'Xóa khỏi mục',
                      style: TextStyle(color: AppColors.error),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.error),
                    ),
                    onPressed: () => _confirmDeleteReportRecord(
                      endpoint: '/admin/comment-reports/$reportId',
                      targetLabel: 'bình luận',
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPillBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style:
            TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 11),
      ),
    );
  }

  Future<void> _confirmLockAuthor(int userId, String userName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Khóa tài khoản vi phạm',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: Text(
            'Bạn có chắc muốn khóa tài khoản "$userName"? Người dùng này sẽ bị đăng xuất và không thể đăng bài nữa.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Khóa tài khoản',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref
          .read(dioClientProvider)
          .dio
          .patch('/admin/users/$userId/toggle-active');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Đã khóa tài khoản $userName'),
            backgroundColor: AppColors.success),
      );
      setState(() {});
    } catch (e) {
      if (!mounted) return;
      String errMsg = 'Lỗi khóa tài khoản';
      if (e is DioException && e.response?.data is Map) {
        errMsg = (e.response?.data['error']?['message'] as String?) ?? errMsg;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errMsg), backgroundColor: AppColors.error),
      );
    }
  }

  Future<void> _promptHideOrDeleteReport({
    required String endpoint,
    required String action,
    required String title,
    required String defaultReason,
    required String confirmLabel,
    required Color confirmColor,
  }) async {
    final reasonCtrl = TextEditingController(text: defaultReason);
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: TextField(
          controller: reasonCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Lý do xử lý (gửi thông báo tới người đăng)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: confirmColor),
            onPressed: () => Navigator.pop(ctx, reasonCtrl.text.trim()),
            child: Text(confirmLabel,
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    Future.delayed(const Duration(milliseconds: 350), reasonCtrl.dispose);
    if (reason != null) {
      await _handleReportAction(endpoint, action, reason: reason);
    }
  }

  Future<void> _handleReportAction(String endpoint, String action,
      {String? reason}) async {
    try {
      final res = await ref.read(dioClientProvider).dio.patch(
        endpoint,
        data: {
          'action': action,
          if (reason != null && reason.isNotEmpty) 'reason': reason,
        },
      );
      if (!mounted) return;
      final msg = (res.data?['message'] as String?) ?? 'Đã xử lý báo cáo';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: AppColors.success),
      );
      await _loadOpenReportCount();
      if (mounted) setState(() {});
    } catch (e) {
      if (!mounted) return;
      String errMsg = 'Lỗi xử lý báo cáo';
      if (e is DioException && e.response?.data is Map) {
        errMsg = (e.response?.data['error']?['message'] as String?) ?? errMsg;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errMsg), backgroundColor: AppColors.error),
      );
    }
  }

  Future<void> _confirmDeleteClaim(
    int claimId,
    String postTitle, {
    bool isLastItemOnPage = false,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Xóa yêu cầu trao trả',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        content: Text(
          'Bạn có chắc muốn xóa yêu cầu nhận đồ của tin "$postTitle" khỏi danh sách? Thao tác này không làm ảnh hưởng đến tin đăng gốc.',
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Xóa yêu cầu',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final res = await ref
          .read(dioClientProvider)
          .dio
          .delete('/admin/claims/$claimId');
      if (!mounted) return;

      final msg =
          (res.data?['message'] as String?) ?? 'Đã xóa yêu cầu khỏi danh sách';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: AppColors.success),
      );

      await _loadPendingClaimCount();
      if (mounted) {
        setState(() {
          if (isLastItemOnPage && _claimPage > 1) {
            _claimPage--;
          }
        });
      }
    } catch (e) {
      if (!mounted) return;
      String errMsg = 'Lỗi xóa yêu cầu trao trả';
      if (e is DioException && e.response?.data is Map) {
        errMsg = (e.response?.data['error']?['message'] as String?) ?? errMsg;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errMsg), backgroundColor: AppColors.error),
      );
    }
  }

  Future<void> _confirmDeleteReportRecord({
    required String endpoint,
    required String targetLabel,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Xóa khỏi danh sách báo cáo',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        content: Text(
          'Xóa mục này khỏi danh sách báo cáo? Thao tác này không làm ảnh hưởng đến $targetLabel.',
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Xóa mục',
              style:
                  TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final res = await ref.read(dioClientProvider).dio.delete(endpoint);
      if (!mounted) return;
      final msg =
          (res.data?['message'] as String?) ?? 'Đã xóa khỏi danh sách báo cáo';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: AppColors.success),
      );
      await _loadOpenReportCount();
      if (mounted) setState(() {});
    } catch (e) {
      if (!mounted) return;
      String errMsg = 'Lỗi xóa mục báo cáo';
      if (e is DioException && e.response?.data is Map) {
        errMsg = (e.response?.data['error']?['message'] as String?) ?? errMsg;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errMsg), backgroundColor: AppColors.error),
      );
    }
  }

  Future<void> _confirmRestorePost(int postId, String postTitle) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hiện lại bài viết',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: Text('Cho bài viết "$postTitle" hiển thị lại trên bảng tin?',
            style: const TextStyle(fontSize: 13)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hiện lại',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final res = await ref
          .read(dioClientProvider)
          .dio
          .patch('/admin/posts/$postId/restore');
      if (!mounted) return;
      final msg = (res.data?['message'] as String?) ?? 'Đã hiện lại bài viết';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: AppColors.success),
      );
      setState(() {});
    } catch (e) {
      if (!mounted) return;
      String errMsg = 'Lỗi hiện lại bài viết';
      if (e is DioException && e.response?.data is Map) {
        errMsg = (e.response?.data['error']?['message'] as String?) ?? errMsg;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errMsg), backgroundColor: AppColors.error),
      );
    }
  }
}
