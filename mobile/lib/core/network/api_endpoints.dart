class ApiEndpoints {
  // Configured via --dart-define=API_BASE_URL=http://<IP_LAN>:8000/api/v1
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000/api/v1',
  );

  // 6.1 Auth
  static const String register = '/auth/register';
  static const String login = '/auth/login';
  static const String refresh = '/auth/refresh';
  static const String logout = '/auth/logout';
  static const String logoutAll = '/auth/logout-all';
  static const String verifyEmail = '/auth/verify-email';
  static const String resendVerification = '/auth/resend-verification';
  static const String forgotPassword = '/auth/forgot-password';
  static const String verifyResetCode = '/auth/verify-reset-code';
  static const String resetPassword = '/auth/reset-password';

  // 6.2 Users
  static const String userMe = '/users/me';
  static const String updatePassword = '/users/me/password';

  // 6.3 Upload
  static const String uploadImage = '/upload/image';
  static String deleteImage(String publicId) => '/upload/image/$publicId';

  // 6.4 Posts
  static const String posts = '/posts';
  static const String myPosts = '/posts/my-posts';
  static const String myBookmarks = '/posts/bookmarks/my-bookmarks';
  static String postDetail(int id) => '/posts/$id';
  static String closePost(int id) => '/posts/$id/close';
  static String postClaims(int id) => '/posts/$id/claims';
  static String postMatches(int id) => '/posts/$id/matches';
  static String toggleBookmark(int id) => '/posts/$id/bookmark';
  static String reportPost(int id) => '/posts/$id/report';
  static String bumpPost(int id) => '/posts/$id/bump';
  static String postComments(int id) => '/posts/$id/comments';
  static String deleteComment(int postId, int commentId) => '/posts/$postId/comments/$commentId';
  static const String postSearch = '/posts/search';

  // 6.5 Claims
  static const String claims = '/claims';
  static const String myClaims = '/claims/my-claims';
  static String claimDetail(int id) => '/claims/$id';

  // 6.6 Notifications
  static const String notifications = '/notifications';
  static const String unreadCount = '/notifications/unread-count';
  static const String readAllNotifications = '/notifications/read-all';
  static String readNotification(int id) => '/notifications/$id/read';
  static String deleteNotification(int id) => '/notifications/$id';
  static const String deleteReadNotifications = '/notifications/read-all';

  // 6.7 Master Data
  static const String categories = '/categories';
  static const String locations = '/locations';

  // 6.8 Admin
  static const String adminPosts = '/admin/posts';
  static String adminReviewPost(int id) => '/admin/posts/$id/status';
  static String adminDeletePost(int id) => '/admin/posts/$id';
  static const String adminClaims = '/admin/claims';
  static String adminResolveClaim(int id) => '/admin/claims/$id/resolve';
  static String adminRejectClaim(int id) => '/admin/claims/$id/reject';
  static const String adminUsers = '/admin/users';
  static String adminToggleUser(int id) => '/admin/users/$id/toggle-active';
  static const String adminStatistics = '/admin/statistics';

    static String adminDeleteClaim(int id) => '/admin/claims/$id';
}
