import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../auth/domain/user_model.dart';
import '../../../auth/presentation/auth_notifier.dart';
import '../posts_notifier.dart';
import '../posts_state.dart';
import '../widgets/post_card.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);

    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        final type = _tabController.index == 0 ? 'lost' : 'found';
        ref.read(postsNotifierProvider.notifier).setType(type);
      }
    });

    // Infinite scroll: SPEC §10 (extentAfter < 200)
    _scrollController.addListener(() {
      if (_scrollController.position.extentAfter < 200) {
        ref.read(postsNotifierProvider.notifier).fetchPosts(refresh: false);
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(postsNotifierProvider);
    final authState = ref.watch(authNotifierProvider);

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: const Text(
          'Đồ Thất Lạc Cao Thắng',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_none),
            tooltip: 'Thông báo',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Tính năng Thông báo - Code sau')),
              );
            },
          ),
          if (!authState.isAuthenticated)
            TextButton.icon(
              icon: const Icon(Icons.login, color: Colors.white, size: 18),
              label: const Text(
                'Đăng nhập',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              onPressed: () => context.push('/auth'),
            )
          else
            IconButton(
              icon: const Icon(Icons.account_circle, size: 28),
              tooltip: authState.user?.fullName ?? 'Tài khoản',
              onPressed: () => _showUserAccountSheet(context, authState.user!),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(108),
          child: Column(
            children: [
              // Search Bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: TextField(
                  controller: _searchController,
                  onChanged: (val) {
                    ref.read(postsNotifierProvider.notifier).onSearchChanged(val);
                  },
                  decoration: InputDecoration(
                    hintText: 'Tìm theo tên đồ vật, mô tả...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              ref.read(postsNotifierProvider.notifier).onSearchChanged('');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(25),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              // TabBar Lost / Found
              TabBar(
                controller: _tabController,
                indicatorColor: Colors.white,
                indicatorWeight: 3,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white.withOpacity(0.7),
                labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                tabs: const [
                  Tab(text: 'TIN BÁO MẤT'),
                  Tab(text: 'TIN NHẶT ĐƯỢC'),
                ],
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.go('/post/new'),
        backgroundColor: AppColors.secondary,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text(
          'Đăng tin',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          // Filter Chips (Danh mục & Địa điểm)
          _buildFilterChips(state),

          // Main Feed Area
          Expanded(
            child: _buildFeedContent(state),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChips(PostsState state) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(vertical: 6),
      color: Colors.white,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          // Nút Xóa lọc nếu đang có filter
          if (state.selectedCategoryId != null || state.selectedLocationId != null)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ActionChip(
                avatar: const Icon(Icons.close, size: 14, color: AppColors.error),
                label: const Text('Xóa lọc', style: TextStyle(color: AppColors.error, fontSize: 12)),
                backgroundColor: AppColors.error.withOpacity(0.08),
                onPressed: () {
                  ref.read(postsNotifierProvider.notifier).clearFilters();
                },
              ),
            ),

          // Chips Danh mục
          ...state.categories.map((cat) {
            final isSelected = state.selectedCategoryId == cat.id;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FilterChip(
                selected: isSelected,
                label: Text(cat.name, style: TextStyle(fontSize: 12, color: isSelected ? Colors.white : AppColors.textPrimary)),
                selectedColor: AppColors.primary,
                backgroundColor: Colors.grey.shade100,
                checkmarkColor: Colors.white,
                onSelected: (_) {
                  ref.read(postsNotifierProvider.notifier).setCategory(cat.id);
                },
              ),
            );
          }),

          const VerticalDivider(width: 16, indent: 8, endIndent: 8),

          // Chips Địa điểm
          ...state.locations.map((loc) {
            final isSelected = state.selectedLocationId == loc.id;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FilterChip(
                selected: isSelected,
                avatar: Icon(Icons.location_on, size: 14, color: isSelected ? Colors.white : AppColors.textSecondary),
                label: Text(loc.name, style: TextStyle(fontSize: 12, color: isSelected ? Colors.white : AppColors.textPrimary)),
                selectedColor: AppColors.secondary,
                backgroundColor: Colors.grey.shade100,
                checkmarkColor: Colors.white,
                onSelected: (_) {
                  ref.read(postsNotifierProvider.notifier).setLocation(loc.id);
                },
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildFeedContent(PostsState state) {
    // 1. Loading shimmer
    if (state.isLoading) {
      return ListView.builder(
        itemCount: 4,
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemBuilder: (_, __) => const ShimmerLoadingCard(),
      );
    }

    // 2. Error state
    if (state.status == PostsStatus.error && state.posts.isEmpty) {
      return ErrorRetryView(
        message: state.errorMessage ?? 'Không thể tải danh sách bài đăng',
        onRetry: () => ref.read(postsNotifierProvider.notifier).fetchPosts(refresh: true),
      );
    }

    // 3. Empty state
    if (state.isEmpty) {
      return EmptyStateView(
        title: 'Chưa có bài đăng nào',
        subtitle: 'Thử tìm từ khóa khác hoặc xóa bớt bộ lọc',
        actionLabel: 'Xóa bộ lọc',
        onAction: () {
          _searchController.clear();
          ref.read(postsNotifierProvider.notifier).clearFilters();
        },
      );
    }

    // 4. Data list with pull-to-refresh & infinite scroll
    return RefreshIndicator(
      onRefresh: () async {
        await ref.read(postsNotifierProvider.notifier).fetchPosts(refresh: true);
      },
      child: ListView.builder(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: state.posts.length + (state.isLoadingMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index < state.posts.length) {
            final post = state.posts[index];
            return PostCard(
              post: post,
              onTap: () {
                context.push('/post/${post.id}');
              },
            );
          } else {
            // Shimmer loading more indicator at bottom
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
        },
      ),
    );
  }

  void _showUserAccountSheet(BuildContext context, UserModel user) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                backgroundImage: user.avatarUrl != null && user.avatarUrl!.isNotEmpty
                    ? CachedNetworkImageProvider(user.avatarUrl!)
                    : null,
                child: (user.avatarUrl == null || user.avatarUrl!.isEmpty)
                    ? Text(
                        user.fullName.isNotEmpty ? user.fullName[0].toUpperCase() : 'U',
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppColors.primary),
                      )
                    : null,
              ),
              const SizedBox(height: 12),
              Text(user.fullName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(user.email, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
              if (user.department != null && user.department!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text('Khoa: ${user.department}', style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
              ],
              const SizedBox(height: 16),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.person_outline, color: AppColors.primary),
                title: const Text('Hồ sơ & Đổi ảnh đại diện', style: TextStyle(fontWeight: FontWeight.w600)),
                trailing: const Icon(Icons.chevron_right, color: AppColors.textSecondary),
                onTap: () {
                  Navigator.pop(ctx);
                  context.push('/profile');
                },
              ),
              ListTile(
                leading: const Icon(Icons.logout, color: AppColors.error),
                title: const Text('Đăng xuất', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold)),
                onTap: () async {
                  Navigator.pop(ctx);
                  await ref.read(authNotifierProvider.notifier).logout();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Đã đăng xuất thành công')),
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
