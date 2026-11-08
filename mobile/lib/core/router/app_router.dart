import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/presentation/screens/auth_screen.dart';
import '../../features/admin/presentation/screens/admin_portal_screen.dart';
import '../../features/claims/presentation/screens/create_claim_screen.dart';
import '../../features/notifications/presentation/screens/notifications_screen.dart';
import '../../features/posts/domain/post_model.dart';
import '../../features/posts/presentation/screens/home_screen.dart';
import '../../features/posts/presentation/screens/create_post_screen.dart';
import '../../features/posts/presentation/screens/post_detail_screen.dart';
import '../../features/profile/presentation/screens/profile_screen.dart';

class AppRouter {
  static final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

  static final GoRouter router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/home',
    routes: [
      GoRoute(
        path: '/',
        redirect: (context, state) => '/home',
      ),
      GoRoute(
        path: '/auth',
        name: 'auth',
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: '/home',
        name: 'home',
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: '/post/new',
        name: 'create_post',
        builder: (context, state) => const CreatePostScreen(),
      ),
      GoRoute(
        path: '/post/:id',
        name: 'post_detail',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '0') ?? 0;
          return PostDetailScreen(postId: id);
        },
      ),
      GoRoute(
        path: '/post/:id/edit',
        name: 'edit_post',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '0') ?? 0;
          final post = state.extra as PostModel?;
          return CreatePostScreen(editPostId: id, postToEdit: post);
        },
      ),
      GoRoute(
        path: '/claim/new/:postId',
        name: 'create_claim',
        builder: (context, state) {
          final postId = int.tryParse(state.pathParameters['postId'] ?? '0') ?? 0;
          return CreateClaimScreen(postId: postId);
        },
      ),
      GoRoute(
        path: '/notifications',
        name: 'notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/profile',
        name: 'profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/admin',
        name: 'admin',
        builder: (context, state) => const AdminPortalScreen(),
      ),
    ],
  );
}
