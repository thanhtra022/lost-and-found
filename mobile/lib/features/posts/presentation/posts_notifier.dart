import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/presentation/auth_notifier.dart';
import '../data/posts_repository.dart';
import 'posts_state.dart';

final postsRepositoryProvider = Provider<PostsRepository>((ref) {
  final dioClient = ref.watch(dioClientProvider);
  return PostsRepository(dioClient: dioClient);
});

final postsNotifierProvider = StateNotifierProvider<PostsNotifier, PostsState>((ref) {
  final repository = ref.watch(postsRepositoryProvider);
  return PostsNotifier(repository: repository);
});

final myPostsProvider = FutureProvider.autoDispose((ref) {
  return ref.watch(postsRepositoryProvider).getMyPosts();
});

final myBookmarksProvider = FutureProvider.autoDispose((ref) {
  return ref.watch(postsRepositoryProvider).getMyBookmarks();
});

class PostsNotifier extends StateNotifier<PostsState> {
  final PostsRepository repository;
  Timer? _searchDebounceTimer;

  PostsNotifier({required this.repository}) : super(const PostsState()) {
    init();
  }

  Future<void> init() async {
    await fetchMasterData();
    await fetchPosts(refresh: true);
  }

  Future<void> fetchMasterData() async {
    final catResult = await repository.getCategories();
    final locResult = await repository.getLocations();

    catResult.when(
      success: (categories) {
        state = state.copyWith(categories: categories);
      },
      failure: (_) {},
    );

    locResult.when(
      success: (locations) {
        state = state.copyWith(locations: locations);
      },
      failure: (_) {},
    );
  }

  Future<void> fetchPosts({bool refresh = false}) async {
    if (refresh) {
      state = state.copyWith(
        status: PostsStatus.loading,
        page: 1,
        hasMore: true,
        errorMessage: null,
      );
    } else {
      if (!state.hasMore || state.isLoadingMore) return;
      state = state.copyWith(isLoadingMore: true);
    }

    final currentPage = refresh ? 1 : state.page;

    final result = await repository.getPosts(
      type: state.selectedType,
      categoryId: state.selectedCategoryId,
      locationId: state.selectedLocationId,
      q: state.searchQuery,
      page: currentPage,
      limit: 20,
    );

    result.when(
      success: (newPosts) {
        final allPosts = refresh ? newPosts : [...state.posts, ...newPosts];
        state = state.copyWith(
          status: PostsStatus.loaded,
          posts: allPosts,
          page: currentPage + 1,
          hasMore: newPosts.length >= 20,
          isLoadingMore: false,
          errorMessage: null,
        );
      },
      failure: (error) {
        state = state.copyWith(
          status: refresh ? PostsStatus.error : state.status,
          isLoadingMore: false,
          errorMessage: error.message,
        );
      },
    );
  }

  void setType(String type) {
    if (state.selectedType == type) return;
    state = state.copyWith(selectedType: type);
    fetchPosts(refresh: true);
  }

  void setCategory(int? categoryId) {
    if (categoryId == null || state.selectedCategoryId == categoryId) {
      state = state.copyWith(clearCategory: true);
    } else {
      state = state.copyWith(selectedCategoryId: categoryId);
    }
    fetchPosts(refresh: true);
  }

  void setLocation(int? locationId) {
    if (locationId == null || state.selectedLocationId == locationId) {
      state = state.copyWith(clearLocation: true);
    } else {
      state = state.copyWith(selectedLocationId: locationId);
    }
    fetchPosts(refresh: true);
  }

  void applyCombinedFilter({int? categoryId, int? locationId}) {
    state = state.copyWith(
      selectedCategoryId: categoryId,
      clearCategory: categoryId == null,
      selectedLocationId: locationId,
      clearLocation: locationId == null,
    );
    fetchPosts(refresh: true);
  }

  void onSearchChanged(String query) {
    _searchDebounceTimer?.cancel();
    _searchDebounceTimer = Timer(const Duration(milliseconds: 400), () {
      state = state.copyWith(searchQuery: query);
      fetchPosts(refresh: true);
    });
  }

  void clearFilters() {
    state = state.copyWith(
      clearCategory: true,
      clearLocation: true,
      searchQuery: '',
    );
    fetchPosts(refresh: true);
  }

  @override
  void dispose() {
    _searchDebounceTimer?.cancel();
    super.dispose();
  }
}
