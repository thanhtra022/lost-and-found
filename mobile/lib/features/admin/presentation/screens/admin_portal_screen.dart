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
    _tabController = TabController(length: 3, vsync: this);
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
          tabs: const [
            Tab(icon: Icon(Icons.rate_review_outlined), text: 'Duyệt tin'),
            Tab(icon: Icon(Icons.handshake_outlined), text: 'Trao trả đồ'),
            Tab(icon: Icon(Icons.people_outline), text: 'Tài khoản'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildPendingPostsTab(),
          _buildClaimsTab(),
          _buildUsersTab(),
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
                activeColor: AppColors.primary,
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
}
