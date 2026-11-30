import 'package:dio/dio.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/errors/result.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/dio_client.dart';
import '../domain/post_model.dart';

class PostsRepository {
  final DioClient dioClient;

  PostsRepository({required this.dioClient});

  Future<Result<List<PostModel>>> getPosts({
    String? type,
    int? categoryId,
    int? locationId,
    String? q,
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final queryParams = <String, dynamic>{
        'page': page,
        'limit': limit,
        if (type != null && type.isNotEmpty) 'type': type,
        if (categoryId != null) 'category_id': categoryId,
        if (locationId != null) 'location_id': locationId,
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      };

     final hasQuery = q != null && q.trim().isNotEmpty;

final response = await dioClient.dio.get(
  hasQuery ? ApiEndpoints.postSearch : ApiEndpoints.posts,
  queryParameters: queryParams,
);
      final items = response.data['items'] as List<dynamic>;
      final posts = items
          .map((item) => PostModel.fromJson(item as Map<String, dynamic>))
          .toList();

      return Result.success(posts);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<List<CategoryModel>>> getCategories() async {
    try {
      final response = await dioClient.dio.get(ApiEndpoints.categories);
      final items = response.data as List<dynamic>;
      final categories = items
          .map((item) => CategoryModel.fromJson(item as Map<String, dynamic>))
          .toList();
      return Result.success(categories);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<List<LocationModel>>> getLocations() async {
    try {
      final response = await dioClient.dio.get(ApiEndpoints.locations);
      final items = response.data as List<dynamic>;
      final locations = items
          .map((item) => LocationModel.fromJson(item as Map<String, dynamic>))
          .toList();
      return Result.success(locations);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<PostModel>> getPostDetail(int id) async {
    try {
      final response = await dioClient.dio.get(ApiEndpoints.postDetail(id));
      final post = PostModel.fromJson(response.data as Map<String, dynamic>);
      return Result.success(post);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<PostModel>> createPost({
    required String type,
    required String title,
    required String description,
    required int categoryId,
    required int locationId,
    required DateTime eventTime,
    String? contactPhone,
    String? secretDetails,
    required List<Map<String, dynamic>> images,
  }) async {
    try {
      final response = await dioClient.dio.post(
        ApiEndpoints.posts,
        data: {
          'type': type,
          'title': title.trim(),
          'description': description.trim(),
          'category_id': categoryId,
          'location_id': locationId,
          'event_time': eventTime.toIso8601String(),
          if (contactPhone != null && contactPhone.trim().isNotEmpty)
            'contact_phone': contactPhone.trim(),
          if (secretDetails != null && secretDetails.trim().isNotEmpty)
            'secret_details': secretDetails.trim(),
          'images': images,
        },
      );
      final post = PostModel.fromJson(response.data as Map<String, dynamic>);
      return Result.success(post);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<PostModel>> updatePost({
    required int id,
    required String title,
    required String description,
    required int categoryId,
    required int locationId,
    required DateTime eventTime,
    String? contactPhone,
    String? secretDetails,
    required List<Map<String, dynamic>> images,
  }) async {
    try {
      final response = await dioClient.dio.patch(
        ApiEndpoints.postDetail(id),
        data: {
          'title': title.trim(),
          'description': description.trim(),
          'category_id': categoryId,
          'location_id': locationId,
          'event_time': eventTime.toIso8601String(),
          if (contactPhone != null && contactPhone.trim().isNotEmpty)
            'contact_phone': contactPhone.trim(),
          if (secretDetails != null && secretDetails.trim().isNotEmpty)
            'secret_details': secretDetails.trim(),
          'images': images,
        },
      );
      final post = PostModel.fromJson(response.data as Map<String, dynamic>);
      return Result.success(post);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<List<PostModel>>> getMyPosts({
  int page = 1,
  int limit = 20,
}) async {
  try {
    final response = await dioClient.dio.get(
      ApiEndpoints.myPosts,
      queryParameters: {'page': page, 'limit': limit},
    );

    final items = response.data['items'] as List<dynamic>;
    final posts = items
        .map((item) => PostModel.fromJson(item as Map<String, dynamic>))
        .toList();

    return Result.success(posts);
  } on DioException catch (e) {
    return Result.failure(AppError.fromDioException(e));
  } catch (e) {
    return Result.failure(AppError.client(e.toString()));
  }
}

  Future<Result<bool>> toggleBookmark(int id) async {
    try {
      final response = await dioClient.dio.post(ApiEndpoints.toggleBookmark(id));
      final isBookmarked = response.data['bookmarked'] as bool? ?? false;
      return Result.success(isBookmarked);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<List<PostModel>>> getMyBookmarks({
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final response = await dioClient.dio.get(
        ApiEndpoints.myBookmarks,
        queryParameters: {'page': page, 'limit': limit},
      );
      final items = response.data['items'] as List<dynamic>;
      final posts = items
          .map((item) => PostModel.fromJson(item as Map<String, dynamic>))
          .toList();
      return Result.success(posts);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<bool>> deletePost(int id) async {
    try {
      await dioClient.dio.delete('/posts/$id');
      return Result.success(true);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<PostModel>> closePost(int id) async {
    try {
      final res = await dioClient.dio.patch('/posts/$id/close');
      return Result.success(PostModel.fromJson(res.data as Map<String, dynamic>));
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<PostModel>> reopenPost(int id) async {
    try {
      final res = await dioClient.dio.patch('/posts/$id/reopen');
      return Result.success(PostModel.fromJson(res.data as Map<String, dynamic>));
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<String>> reportPost(int id, String reason, String? detail) async {
    try {
      final res = await dioClient.dio.post(
        '/posts/$id/report',
        data: {'reason': reason, 'detail': detail},
      );
      return Result.success(res.data['message'] as String? ?? 'Đã gửi báo cáo');
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<String>> reportComment(int postId, int commentId, String reason, String? detail) async {
    try {
      final res = await dioClient.dio.post(
        '/posts/$postId/comments/$commentId/report',
        data: {'reason': reason, 'detail': detail},
      );
      return Result.success(res.data['message'] as String? ?? 'Đã gửi báo cáo bình luận');
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<List<CommentModel>>> getComments(int postId) async {
    try {
      final res = await dioClient.dio.get('/posts/$postId/comments');
      final items = res.data as List<dynamic>;
      return Result.success(items.map((i) => CommentModel.fromJson(i as Map<String, dynamic>)).toList());
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<CommentModel>> createComment(int postId, String content) async {
    try {
      final res = await dioClient.dio.post('/posts/$postId/comments', data: {'content': content});
      return Result.success(CommentModel.fromJson(res.data as Map<String, dynamic>));
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }

  Future<Result<bool>> deleteComment(int postId, int commentId) async {
    try {
      await dioClient.dio.delete('/posts/$postId/comments/$commentId');
      return Result.success(true);
    } on DioException catch (e) {
      return Result.failure(AppError.fromDioException(e));
    } catch (e) {
      return Result.failure(AppError.client(e.toString()));
    }
  }
}
