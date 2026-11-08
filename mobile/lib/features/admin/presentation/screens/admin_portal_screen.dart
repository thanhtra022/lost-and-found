import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/presentation/auth_notifier.dart';

class AdminPortalScreen extends ConsumerStatefulWidget {
  const AdminPortalScreen({super.key});

  @override
  ConsumerState<AdminPortalScreen> createState() => _AdminPortalScreenState();
}

class _AdminPortalScreenState extends ConsumerState<AdminPortalScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authNotifierProvider).user;
    if (user?.role != 'admin') {
      return Scaffold(
        appBar: AppBar(title: const Text('Từ chối truy cập')),
        body: const Center(
          child: Text('Bạn không có quyền truy cập vào Phân hệ Quản trị viên.'),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Admin Portal', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.primary,
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppColors.primary,
          unselectedLabelColor: const Color(0xFF64748B),
          indicatorColor: AppColors.primary,
          isScrollable: true,
          tabs: const [
            Tab(icon: Icon(Icons.rate_review_outlined), text: 'Duyệt tin'),
            Tab(icon: Icon(Icons.handshake_outlined), text: 'Trao trả đồ'),
            Tab(icon: Icon(Icons.people_outline), text: 'Tài khoản'),
            Tab(icon: Icon(Icons.bar_chart_outlined), text: 'Thống kê'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildPendingPostsTab(),
          _buildClaimsTab(),
          _buildUsersTab(),
          _buildStatisticsTab(),
        ],
      ),
    );
  }

  Widget _buildPendingPostsTab() {
    return FutureBuilder(
      future: ref.read(dioClientProvider).dio.get('/admin/posts/pending'),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Lỗi tải danh sách: ${snapshot.error}'));
        }
        final data = snapshot.data?.data;
        final items = (data?['items'] as List<dynamic>?) ?? [];
        if (items.isEmpty) {
          return const Center(child: Text('Hiện không có bài viết nào chờ duyệt'));
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            final postId = item['id'];
            final title = item['title'] ?? 'Tin không tiêu đề';
            final desc = item['description'] ?? '';

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 6),
                    Text(desc, maxLines: 2, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: () => _reviewPost(postId, 'reject'),
                          style: OutlinedButton.styleFrom(foregroundColor: AppColors.error),
                          child: const Text('Từ chối'),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () => _reviewPost(postId, 'approve'),
                          style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
                          child: const Text('Phê duyệt'),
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
    );
  }

  Widget _buildClaimsTab() {
    return FutureBuilder(
      future: ref.read(dioClientProvider).dio.get('/admin/claims'),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Lỗi tải danh sách claim: ${snapshot.error}'));
        }
        final list = (snapshot.data?.data as List<dynamic>?) ?? [];
        if (list.isEmpty) {
          return const Center(child: Text('Chưa có yêu cầu nhận đồ nào cần đối chiếu'));
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          itemBuilder: (context, index) {
            final claim = list[index];
            final claimId = claim['id'];
            final desc = claim['description'] ?? '';
            final status = claim['status'] ?? 'pending';

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                title: Text('Yêu cầu nhận đồ #$claimId', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('Minh chứng: $desc\nTrạng thái: $status'),
                trailing: status == 'pending'
                    ? ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                        onPressed: () => _resolveClaim(claimId),
                        child: const Text('Chốt trao trả'),
                      )
                    : Chip(label: Text(status.toString().toUpperCase())),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildUsersTab() {
    return FutureBuilder(
      future: ref.read(dioClientProvider).dio.get('/admin/users'),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Lỗi tải danh sách người dùng: ${snapshot.error}'));
        }
        final users = (snapshot.data?.data as List<dynamic>?) ?? [];

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: users.length,
          itemBuilder: (context, index) {
            final u = users[index];
            final userId = u['id'];
            final name = u['full_name'] ?? '';
            final email = u['email'] ?? '';
            final isActive = u['is_active'] ?? true;

            return ListTile(
              leading: CircleAvatar(child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?')),
              title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(email),
              trailing: Switch(
                value: isActive,
                activeThumbColor: AppColors.primary,
                onChanged: (val) => _toggleUserActive(userId),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _reviewPost(int postId, String decision) async {
    try {
      await ref.read(dioClientProvider).dio.patch(
        '/admin/posts/$postId/review',
        data: {
          'decision': decision,
          'reason': decision == 'reject' ? 'Không phù hợp quy định trường' : null,
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Đã xử lý bài viết #$postId thành công')),
        );
        setState(() {});
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi xử lý bài viết: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  Future<void> _resolveClaim(int claimId) async {
    try {
      final res = await ref.read(dioClientProvider).dio.patch(
        '/admin/claims/$claimId/resolve',
        data: {'admin_note': 'Đã đối chiếu thông tin hợp lệ tại quầy'},
      );
      final code = res.data['handover_code'];
      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Bàn giao thành công!'),
            content: Text('Đã tạo mã nhận đồ bí mật: $code\nĐiểm uy tín của người nhặt đã được cộng +10.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đóng')),
            ],
          ),
        );
        setState(() {});
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi trao trả: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  Future<void> _toggleUserActive(int userId) async {
    try {
      await ref.read(dioClientProvider).dio.patch('/admin/users/$userId/toggle-active');
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi: $e'), backgroundColor: AppColors.error),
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
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('Lỗi nạp thống kê: ${snapshot.error}'),
                const SizedBox(height: 8),
                ElevatedButton(
                  onPressed: () => setState(() {}),
                  child: const Text('Thử lại'),
                ),
              ],
            ),
          );
        }
        final stats = snapshot.data?.data as Map<String, dynamic>? ?? {};
        final totalPosts = stats['total_posts'] ?? 0;
        final totalLost = stats['total_lost'] ?? 0;
        final totalFound = stats['total_found'] ?? 0;
        final totalResolved = stats['total_resolved'] ?? 0;
        final totalUsers = stats['total_users'] ?? 0;
        final totalClaims = stats['total_claims'] ?? 0;
        final resolvedRate = stats['resolved_rate'] ?? 0.0;
        final topLocations = (stats['top_locations'] as List<dynamic>?) ?? [];

        return RefreshIndicator(
          onRefresh: () async => setState(() {}),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Chỉ số Hoạt động Hệ thống',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.primary),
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
                      subtitle: 'Tỷ lệ: $resolvedRate%',
                      icon: Icons.task_alt,
                      color: Colors.green,
                    ),
                    _buildKpiCard(
                      title: 'Người dùng',
                      value: '$totalUsers',
                      subtitle: 'Tài khoản trường',
                      icon: Icons.group_outlined,
                      color: Colors.purple,
                    ),
                    _buildKpiCard(
                      title: 'Yêu cầu nhận đồ',
                      value: '$totalClaims',
                      subtitle: 'Đơn đối soát',
                      icon: Icons.assignment_turned_in_outlined,
                      color: Colors.orange,
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const Text(
                  'Top 5 Vị trí Thất lạc Nhiều Nhất',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.primary),
                ),
                const SizedBox(height: 12),
                Card(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: topLocations.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final loc = topLocations[index];
                      final name = loc['location_name'] ?? 'Chưa xác định';
                      final count = loc['count'] ?? 0;

                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: index < 3 ? AppColors.primary : Colors.grey.shade300,
                          child: Text(
                            '${index + 1}',
                            style: TextStyle(
                              color: index < 3 ? Colors.white : Colors.black87,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '$count tin',
                            style: TextStyle(color: Colors.blue.shade800, fontWeight: FontWeight.bold, fontSize: 12),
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
              Text(title, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
              Icon(icon, color: color, size: 20),
            ],
          ),
          Text(
            value,
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: color),
          ),
          Text(subtitle, style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
        ],
      ),
    );
  }
}
