import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lost_and_found_mobile/core/theme/app_theme.dart';
import 'package:lost_and_found_mobile/core/widgets/state_views.dart';

void main() {
  testWidgets('App theme and empty view smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const Scaffold(
          body: EmptyView(title: 'Chưa có tin đăng'),
        ),
      ),
    );
    expect(find.text('Chưa có tin đăng'), findsOneWidget);
  });
}
