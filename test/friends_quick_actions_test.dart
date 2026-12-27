import 'package:cuqter/Screen/profile/contact_screen.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapWithApp({
  required Widget child,
  Brightness brightness = Brightness.dark,
}) {
  return MaterialApp(
    theme: ThemeData(
      brightness: brightness,
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primaryBrand,
        brightness: brightness,
      ).copyWith(
        surface: AppColors.primaryBg(brightness == Brightness.dark),
        onSurface: AppColors.textMain(brightness == Brightness.dark),
        surfaceContainerHighest:
            AppColors.elevatedSurface(brightness == Brightness.dark),
      ),
    ),
    home: Scaffold(body: child),
  );
}

void main() {
  group('FriendsQuickActions Widget Tests', () {
    testWidgets(
      'renders New contact and New group with Coming Soon badge and handles taps',
      (WidgetTester tester) async {
        var newContactTaps = 0;
        var newGroupTaps = 0;

        await tester.pumpWidget(
          _wrapWithApp(
            child: FriendsQuickActions(
              onNewContact: () => newContactTaps++,
              onNewGroup: () => newGroupTaps++,
            ),
          ),
        );

        expect(find.text('New contact'), findsOneWidget);
        expect(find.text('New group'), findsOneWidget);
        expect(find.text('Coming Soon'), findsOneWidget);
        expect(find.bySemanticsLabel('New contact'), findsOneWidget);
        expect(
          find.bySemanticsLabel('New group, coming soon'),
          findsOneWidget,
        );

        await tester.tap(find.text('New contact'));
        await tester.pump();
        expect(newContactTaps, equals(1));
        expect(newGroupTaps, equals(0));

        await tester.tap(find.text('New group'));
        await tester.pump();
        expect(newGroupTaps, equals(1));
      },
    );

    testWidgets(
      'renders cleanly in light mode on compact 320px phone width',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 480);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _wrapWithApp(
            brightness: Brightness.light,
            child: FriendsQuickActions(
              onNewContact: () {},
              onNewGroup: () {},
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('New contact'), findsOneWidget);
        expect(find.text('New group'), findsOneWidget);
        expect(find.text('Coming Soon'), findsOneWidget);
      },
    );
  });
}
