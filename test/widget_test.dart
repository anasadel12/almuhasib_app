import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:almuhasib_app/core/theme/app_theme.dart';
import 'package:almuhasib_app/widgets/app_logo_widget.dart';

void main() {
  testWidgets('AppLogoWidget renders without crashing', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Center(
            child: AppLogoWidget(logoPath: ''),
          ),
        ),
      ),
    );

    expect(find.byType(AppLogoWidget), findsOneWidget);
  });
}
