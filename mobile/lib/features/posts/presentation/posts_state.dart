import '../domain/post_model.dart';

enum PostsStatus {
  initial,
  loading,
  loaded,
  error,
}

class PostsState {
  final PostsStatus status;
  final List<PostModel> posts;
  final List<CategoryModel> categories;
  final List<LocationModel> locations;
  final String selectedType; // 'lost' | 'found'
  final int? selectedCategoryId;
  final int? selectedLocationId;
  final String searchQuery;
  final int page;
  final bool hasMore;
  final bool isLoadingMore;
  final String? errorMessage;

  const PostsState({
    this.status = PostsStatus.initial,
    this.posts = const [],
    this.categories = const [],
    this.locations = const [],
    this.selectedType = 'lost',
    this.selectedCategoryId,
    this.selectedLocationId,
    this.searchQuery = '',
    this.page = 1,
    this.hasMore = true,
    this.isLoadingMore = false,
    this.errorMessage,
  });

  bool get isLoading => status == PostsStatus.loading && posts.isEmpty;
  bool get isEmpty => status == PostsStatus.loaded && posts.isEmpty;

  PostsState copyWith({
    PostsStatus? status,
    List<PostModel>? posts,
    List<CategoryModel>? categories,
    List<LocationModel>? locations,
    String? selectedType,
    int? selectedCategoryId,
    int? selectedLocationId,
    String? searchQuery,
    int? page,
    bool? hasMore,
    bool? isLoadingMore,
    String? errorMessage,
    bool clearCategory = false,
    bool clearLocation = false,
  }) {
    return PostsState(
      status: status ?? this.status,
      posts: posts ?? this.posts,
      categories: categories ?? this.categories,
      locations: locations ?? this.locations,
      selectedType: selectedType ?? this.selectedType,
      selectedCategoryId: clearCategory ? null : (selectedCategoryId ?? this.selectedCategoryId),
      selectedLocationId: clearLocation ? null : (selectedLocationId ?? this.selectedLocationId),
      searchQuery: searchQuery ?? this.searchQuery,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      errorMessage: errorMessage,
    );
  }
}
