class CategoryModel {
  final int id;
  final String name;
  final String icon;

  const CategoryModel({
    required this.id,
    required this.name,
    required this.icon,
  });

  factory CategoryModel.fromJson(Map<String, dynamic> json) {
    return CategoryModel(
      id: json['id'] as int,
      name: json['name'] as String,
      icon: json['icon'] as String? ?? 'category',
    );
  }
}

class LocationModel {
  final int id;
  final String name;
  final String? description;

  const LocationModel({
    required this.id,
    required this.name,
    this.description,
  });

  factory LocationModel.fromJson(Map<String, dynamic> json) {
    return LocationModel(
      id: json['id'] as int,
      name: json['name'] as String,
      description: json['description'] as String?,
    );
  }
}

class PostImageModel {
  final int id;
  final String url;
  final String publicId;
  final int sortOrder;

  const PostImageModel({
    required this.id,
    required this.url,
    required this.publicId,
    required this.sortOrder,
  });

  factory PostImageModel.fromJson(Map<String, dynamic> json) {
    return PostImageModel(
      id: json['id'] as int,
      url: json['url'] as String,
      publicId: json['public_id'] as String,
      sortOrder: json['sort_order'] as int? ?? 0,
    );
  }
}

class PostAuthorModel {
  final int id;
  final String fullName;
  final String? avatarUrl;
  final int reputationScore;

  const PostAuthorModel({
    required this.id,
    required this.fullName,
    this.avatarUrl,
    this.reputationScore = 0,
  });

  factory PostAuthorModel.fromJson(Map<String, dynamic> json) {
    return PostAuthorModel(
      id: json['id'] as int,
      fullName: json['full_name'] as String,
      avatarUrl: json['avatar_url'] as String?,
      reputationScore: json['reputation_score'] as int? ?? 0,
    );
  }
}

class PostModel {
  final int id;
  final int userId;
  final String type; // 'lost' | 'found'
  final String title;
  final String description;
  final DateTime eventTime;
  final String? storageNote;
  final String? contactPhone;
  final String status;
  final DateTime? bumpedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final CategoryModel category;
  final LocationModel location;
  final PostAuthorModel author;
  final List<PostImageModel> images;
  final String? secretDetails;
  final bool isOwner;
  final bool isBookmarked;
  final bool hasClaimed;
  final bool hasReported;
  final String? myClaimStatus;
  final String? rejectReason;

  const PostModel({
    required this.id,
    required this.userId,
    required this.type,
    required this.title,
    required this.description,
    required this.eventTime,
    this.storageNote,
    this.contactPhone,
    required this.status,
    this.bumpedAt,
    required this.createdAt,
    required this.updatedAt,
    required this.category,
    required this.location,
    required this.author,
    this.images = const [],
    this.secretDetails,
    this.isOwner = false,
    this.isBookmarked = false,
    this.hasClaimed = false,
    this.hasReported = false,
    this.myClaimStatus,
    this.rejectReason,
  });

  bool get isLost => type == 'lost';
  bool get isFound => type == 'found';
  bool get isResolved => status == 'resolved';
  bool get isClosed => status == 'closed';
  bool get isHandoverPending => status == 'handover_pending';

  factory PostModel.fromJson(Map<String, dynamic> json) {
    return PostModel(
      id: json['id'] as int,
      userId: json['user_id'] as int,
      type: json['type'] as String,
      title: json['title'] as String,
      description: json['description'] as String,
      eventTime: DateTime.parse(json['event_time'] as String),
      storageNote: json['storage_note'] as String?,
      contactPhone: json['contact_phone'] as String?,
      status: json['status'] as String,
      bumpedAt: json['bumped_at'] != null ? DateTime.parse(json['bumped_at'] as String) : null,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      category: CategoryModel.fromJson(json['category'] as Map<String, dynamic>),
      location: LocationModel.fromJson(json['location'] as Map<String, dynamic>),
      author: PostAuthorModel.fromJson(json['author'] as Map<String, dynamic>),
      images: (json['images'] as List<dynamic>?)
              ?.map((item) => PostImageModel.fromJson(item as Map<String, dynamic>))
              .toList() ??
          [],
      secretDetails: json['secret_details'] as String?,
      isOwner: json['is_owner'] as bool? ?? false,
      isBookmarked: json['is_bookmarked'] as bool? ?? false,
      hasClaimed: json['has_claimed'] as bool? ?? false,
      hasReported: json['has_reported'] as bool? ?? false,
      myClaimStatus: json['my_claim_status'] as String?,
      rejectReason: json['reject_reason'] as String?,
    );
  }

  PostModel copyWith({
    bool? isBookmarked,
    bool? hasClaimed,
    bool? hasReported,
    String? myClaimStatus,
  }) {
    return PostModel(
      id: id,
      userId: userId,
      type: type,
      title: title,
      description: description,
      eventTime: eventTime,
      storageNote: storageNote,
      contactPhone: contactPhone,
      status: status,
      bumpedAt: bumpedAt,
      createdAt: createdAt,
      updatedAt: updatedAt,
      category: category,
      location: location,
      author: author,
      images: images,
      secretDetails: secretDetails,
      isOwner: isOwner,
      isBookmarked: isBookmarked ?? this.isBookmarked,
      hasClaimed: hasClaimed ?? this.hasClaimed,
      hasReported: hasReported ?? this.hasReported,
      myClaimStatus: myClaimStatus ?? this.myClaimStatus,
      rejectReason: rejectReason,
    );
  }
}

class CommentModel {
  final int id;
  final int postId;
  final int userId;
  final String content;
  final DateTime createdAt;
  final PostAuthorModel user;
  final bool hasReported;

  const CommentModel({
    required this.id,
    required this.postId,
    required this.userId,
    required this.content,
    required this.createdAt,
    required this.user,
    this.hasReported = false,
  });

  factory CommentModel.fromJson(Map<String, dynamic> json) {
    return CommentModel(
      id: json['id'] as int,
      postId: json['post_id'] as int,
      userId: json['user_id'] as int,
      content: json['content'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      user: PostAuthorModel.fromJson(json['user'] as Map<String, dynamic>),
      hasReported: json['has_reported'] as bool? ?? false,
    );
  }
}
