import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/presentation/screens/auth_screen.dart';
import '../../features/posts/presentation/screens/home_screen.dart';
import '../../features/posts/presentation/screens/post_detail_screen.dart';

import '../../features/profile/presentation/screens/profile_screen.dart';

class AppRouter {
  static final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

  static final GoRouter router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/home',
    routes: [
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
        builder: (context, state) => Scaffold(
          appBar: AppBar(title: const Text('Đăng tin mới')),
          body: const Center(
            child: Text(
              'Màn hình 04: Đăng tin mới - Code sau',
              style: TextStyle(fontSize: 16, color: Colors.grey),
            ),
          ),
        ),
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
        path: '/claim/new/:postId',
        name: 'create_claim',
        builder: (context, state) {
          final postId = state.pathParameters['postId'] ?? '0';
          return Scaffold(
            appBar: AppBar(title: const Text('Gửi yêu cầu nhận lại đồ')),
            body: Center(child: Text('Màn hình 05: Gửi yêu cầu nhận lại đồ cho tin #$postId - Code sau')),
          );
        },
      ),
      GoRoute(
        path: '/profile',
        name: 'profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/admin',
        name: 'admin',
        builder: (context, state) => Scaffold(
          appBar: AppBar(title: const Text('Cổng quản trị')),
          body: const Center(child: Text('Màn hình 07: Cổng quản trị - Code sau')),
        ),
      ),
    ],
  );
}
