import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/category_icon_helper.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../auth/domain/user_model.dart';
import '../../../auth/presentation/auth_notifier.dart';
import '../../../notifications/presentation/notifications_notifier.dart';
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
  final FocusNode _searchFocusNode = FocusNode();
  bool _showSuggestions = false;

  final List<String> _suggestedKeywords = [
    'Thẻ sinh viên',
    'Ví tiền',
    'Chìa khóa xe',
    'Tai nghe',
    'Tòa A',
    'Thư viện',
    'Căn tin',
  ];

  @override
  void initState() {
    super.initState();
    final selectedType = ref.read(postsNotifierProvider).selectedType;

    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: selectedType == 'found' ? 1 : 0,
    );

    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        final type = _tabController.index == 0 ? 'lost' : 'found';
        ref.read(postsNotifierProvider.notifier).setType(type);
      }
    });

    _searchFocusNode.addListener(() {
      setState(() {
        _showSuggestions = _searchFocusNode.hasFocus;
      });
    });

    // Infinite scroll: SPEC §10 (extentAfter < 200)
    _scrollController.addListener(() {
      if (_scrollController.hasClients && _scrollController.position.extentAfter < 200) {
        ref.read(postsNotifierProvider.notifier).fetchPosts(refresh: false);
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(notificationsNotifierProvider.notifier).fetchUnreadCount();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authNotifierProvider, (previous, next) {
      if (previous?.isAuthenticated != next.isAuthenticated) {
        ref.read(notificationsNotifierProvider.notifier).fetchUnreadCount();
      }
    });

    final state = ref.watch(postsNotifierProvider);
    final authState = ref.watch(authNotifierProvider);
    final notifState = ref.watch(notificationsNotifierProvider);

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: const Text(
          'Đồ Thất Lạc Cao Thắng',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        actions: [
          IconButton(
            icon: notifState.unreadCount > 0
                ? Badge.count(
                    count: notifState.unreadCount,
                    backgroundColor: AppColors.error,
                    child: const Icon(Icons.notifications_outlined),
                  )
                : const Icon(Icons.notifications_none),
            tooltip: 'Thông báo',
            onPressed: () async {
              await context.push('/notifications');
              if (mounted) {
                ref.read(notificationsNotifierProvider.notifier).fetchUnreadCount();
              }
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
                  focusNode: _searchFocusNode,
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
                unselectedLabelColor: Colors.white.withValues(alpha: 0.7),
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
      floatingActionButton: authState.user?.role == 'admin'
          ? null
          : FloatingActionButton.extended(
              onPressed: () => context.go('/post/new'),
              backgroundColor: AppColors.secondary,
              icon: const Icon(Icons.add, color: Colors.white),
              label: const Text(
                'Đăng tin',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
      body: Stack(
        children: [
          Column(
            children: [
              // Thanh Lọc Kết Hợp Siêu Gọn (Chỉ 1 dòng)
              _buildCompactFilterBar(state),

              // Danh sách bài viết
              Expanded(
                child: _buildFeedContent(state),
              ),
            ],
          ),

          // Gợi ý tìm kiếm (Auto-Suggest Overlay)
          if (_showSuggestions)
            _buildSearchSuggestionsOverlay(),
        ],
      ),
    );
  }

  Widget _buildCompactFilterBar(PostsState state) {
    final selectedCat = state.categories.where((c) => c.id == state.selectedCategoryId).firstOrNull;
    final selectedLoc = state.locations.where((l) => l.id == state.selectedLocationId).firstOrNull;
    final hasActiveFilter = selectedCat != null || selectedLoc != null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        children: [
          // Nút Mở BottomSheet Lọc Chi Tiết
          InkWell(
            onTap: () => _showFilterBottomSheet(state),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: hasActiveFilter ? AppColors.primary.withValues(alpha: 0.1) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: hasActiveFilter ? AppColors.primary : const Color(0xFFCBD5E1),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.tune,
                    size: 16,
                    color: hasActiveFilter ? AppColors.primary : const Color(0xFF475569),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Bộ lọc',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: hasActiveFilter ? AppColors.primary : const Color(0xFF334155),
                    ),
                  ),
                  if (hasActiveFilter) ...[
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${(selectedCat != null ? 1 : 0) + (selectedLoc != null ? 1 : 0)}',
                        style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Dải Chip Lọc Nhanh (Scroll Ngang)
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  // Quick Chip: Danh mục
                  InputChip(
                    avatar: Icon(
                      selectedCat != null ? CategoryIconHelper.getIcon(selectedCat.icon) : Icons.category_outlined,
                      size: 14,
                      color: selectedCat != null ? Colors.white : AppColors.primary,
                    ),
                    label: Text(
                      selectedCat != null ? selectedCat.name : 'Danh mục',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: selectedCat != null ? Colors.white : AppColors.textPrimary,
                      ),
                    ),
                    backgroundColor: selectedCat != null ? AppColors.primary : const Color(0xFFF8FAFC),
                    side: BorderSide(color: selectedCat != null ? AppColors.primary : const Color(0xFFE2E8F0)),
                    onPressed: () => _showCategoryPicker(state),
                    onDeleted: selectedCat != null
                        ? () => ref.read(postsNotifierProvider.notifier).setCategory(null)
                        : null,
                    deleteIcon: selectedCat != null ? const Icon(Icons.close, size: 14, color: Colors.white) : null,
                  ),
                  const SizedBox(width: 6),

                  // Quick Chip: Địa điểm
                  InputChip(
                    avatar: Icon(
                      selectedLoc != null ? Icons.check : Icons.location_on_outlined,
                      size: 14,
                      color: selectedLoc != null ? Colors.white : AppColors.secondary,
                    ),
                    label: Text(
                      selectedLoc != null ? selectedLoc.name : 'Địa điểm',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: selectedLoc != null ? Colors.white : AppColors.textPrimary,
                      ),
                    ),
                    backgroundColor: selectedLoc != null ? AppColors.secondary : const Color(0xFFF8FAFC),
                    side: BorderSide(color: selectedLoc != null ? AppColors.secondary : const Color(0xFFE2E8F0)),
                    onPressed: () => _showLocationPicker(state),
                    onDeleted: selectedLoc != null
                        ? () => ref.read(postsNotifierProvider.notifier).setLocation(null)
                        : null,
                    deleteIcon: selectedLoc != null ? const Icon(Icons.close, size: 14, color: Colors.white) : null,
                  ),

                  if (hasActiveFilter) ...[
                    const SizedBox(width: 6),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => ref.read(postsNotifierProvider.notifier).clearFilters(),
                      child: const Text('Xóa lọc', style: TextStyle(color: AppColors.error, fontSize: 12)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchSuggestionsOverlay() {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Material(
        elevation: 6,
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Từ khóa gợi ý tìm kiếm nhanh',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                  ),
                  InkWell(
                    onTap: () {
                      _searchFocusNode.unfocus();
                      setState(() => _showSuggestions = false);
                    },
                    child: const Text(
                      'Đóng',
                      style: TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _suggestedKeywords.map((keyword) {
                  return InkWell(
                    onTap: () {
                      _searchController.text = keyword;
                      ref.read(postsNotifierProvider.notifier).onSearchChanged(keyword);
                      _searchFocusNode.unfocus();
                      setState(() => _showSuggestions = false);
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.history, size: 14, color: Color(0xFF64748B)),
                          const SizedBox(width: 4),
                          Text(
                            keyword,
                            style: const TextStyle(fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.w500),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCategoryPicker(PostsState state) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Chọn Danh mục món đồ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Tất cả'),
                    selected: state.selectedCategoryId == null,
                    onSelected: (_) {
                      ref.read(postsNotifierProvider.notifier).setCategory(null);
                      Navigator.pop(ctx);
                    },
                  ),
                  ...state.categories.map((c) => ChoiceChip(
                        avatar: Icon(
                          CategoryIconHelper.getIcon(c.icon),
                          size: 16,
                          color: state.selectedCategoryId == c.id ? Colors.white : AppColors.primary,
                        ),
                        label: Text(c.name),
                        selected: state.selectedCategoryId == c.id,
                        selectedColor: AppColors.primary,
                        labelStyle: TextStyle(color: state.selectedCategoryId == c.id ? Colors.white : Colors.black87),
                        onSelected: (_) {
                          ref.read(postsNotifierProvider.notifier).setCategory(c.id);
                          Navigator.pop(ctx);
                        },
                      )),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showLocationPicker(PostsState state) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Chọn Địa điểm / Tòa nhà', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Tất cả'),
                    selected: state.selectedLocationId == null,
                    onSelected: (_) {
                      ref.read(postsNotifierProvider.notifier).setLocation(null);
                      Navigator.pop(ctx);
                    },
                  ),
                  ...state.locations.map((l) => ChoiceChip(
                        label: Text(l.name),
                        selected: state.selectedLocationId == l.id,
                        selectedColor: AppColors.secondary,
                        labelStyle: TextStyle(color: state.selectedLocationId == l.id ? Colors.white : Colors.black87),
                        onSelected: (_) {
                          ref.read(postsNotifierProvider.notifier).setLocation(l.id);
                          Navigator.pop(ctx);
                        },
                      )),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showFilterBottomSheet(PostsState state) {
    int? tempCatId = state.selectedCategoryId;
    int? tempLocId = state.selectedLocationId;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SafeArea(
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.85,
              ),
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Bộ lọc kết hợp', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      TextButton(
                        onPressed: () {
                          setSheetState(() {
                            tempCatId = null;
                            tempLocId = null;
                          });
                        },
                        child: const Text('Đặt lại', style: TextStyle(color: AppColors.error)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Danh mục đồ vật', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ChoiceChip(
                                label: const Text('Tất cả'),
                                selected: tempCatId == null,
                                onSelected: (_) => setSheetState(() => tempCatId = null),
                              ),
                              ...state.categories.map((c) => ChoiceChip(
                                    avatar: Icon(
                                      CategoryIconHelper.getIcon(c.icon),
                                      size: 16,
                                      color: tempCatId == c.id ? Colors.white : AppColors.primary,
                                    ),
                                    label: Text(c.name),
                                    selected: tempCatId == c.id,
                                    selectedColor: AppColors.primary,
                                    labelStyle: TextStyle(color: tempCatId == c.id ? Colors.white : Colors.black87),
                                    onSelected: (_) => setSheetState(() => tempCatId = c.id),
                                  )),
                            ],
                          ),
                          const SizedBox(height: 20),
                          const Text('Địa điểm tòa nhà', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ChoiceChip(
                                label: const Text('Tất cả'),
                                selected: tempLocId == null,
                                onSelected: (_) => setSheetState(() => tempLocId = null),
                              ),
                              ...state.locations.map((l) => ChoiceChip(
                                    label: Text(l.name),
                                    selected: tempLocId == l.id,
                                    selectedColor: AppColors.secondary,
                                    labelStyle: TextStyle(color: tempLocId == l.id ? Colors.white : Colors.black87),
                                    onSelected: (_) => setSheetState(() => tempLocId = l.id),
                                  )),
                            ],
                          ),
                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        backgroundColor: AppColors.primary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () {
                        ref.read(postsNotifierProvider.notifier).applyCombinedFilter(
                              categoryId: tempCatId,
                              locationId: tempLocId,
                            );
                        Navigator.pop(ctx);
                      },
                      child: const Text(
                        'Áp dụng bộ lọc',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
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
              if (user.role == 'admin') ...[
                ListTile(
                  leading: const Icon(Icons.admin_panel_settings_outlined, color: AppColors.primary),
                  title: const Text('Cổng Quản trị viên', style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.primary)),
                  trailing: const Icon(Icons.chevron_right, color: AppColors.primary),
                  onTap: () {
                    Navigator.pop(ctx);
                    context.push('/admin');
                  },
                ),
              ],
              ListTile(
                leading: const Icon(Icons.person_outline, color: AppColors.primary),
                title: const Text('Hồ sơ', style: TextStyle(fontWeight: FontWeight.w600)),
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
