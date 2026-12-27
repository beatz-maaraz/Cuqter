import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/widgets/empty_chat_list_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapWithTheme({
  required Widget child,
  Brightness brightness = Brightness.dark,
  bool disableAnimations = false,
}) {
  return MaterialApp(
    theme: ThemeData(
      brightness: brightness,
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primaryBrand,
        brightness: brightness,
      ).copyWith(
        primary: brightness == Brightness.dark
            ? AppColors.accentMonochromeDark
            : AppColors.accentMonochromeLight,
        onPrimary: brightness == Brightness.dark
            ? AppColors.darkBackground
            : AppColors.lightBackground,
      ),
    ),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Scaffold(body: child),
    ),
  );
}

void main() {
  group('EmptyChatListState Widget Tests', () {
    testWidgets(
      'orders mascot, layered avatars, and Start Chat vertically with no empty-state text',
      (WidgetTester tester) async {
        var tapped = 0;

        await tester.pumpWidget(
          _wrapWithTheme(
            child: EmptyChatListState(onStartChat: () => tapped++),
          ),
        );

        // Advance through entrance and multiple ambient waving/blink frames.
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump(const Duration(milliseconds: 2200));

        final mascotFinder = find.bySemanticsLabel(
          'Friendly waving chat mascot',
        );
        final avatarsFinder = find.bySemanticsLabel('User profile avatars');
        final buttonFinder = find.text('Start Chat');

        expect(mascotFinder, findsOneWidget);
        expect(avatarsFinder, findsOneWidget);
        expect(buttonFinder, findsOneWidget);
        expect(
          find.text('No messages yet — Start the conversation'),
          findsNothing,
        );

        // Verify strict top-to-bottom order: mascot -> avatars -> Start Chat.
        final mascotY = tester.getTopLeft(mascotFinder).dy;
        final avatarsY = tester.getTopLeft(avatarsFinder).dy;
        final buttonY = tester.getTopLeft(buttonFinder).dy;
        expect(mascotY, lessThan(avatarsY));
        expect(avatarsY, lessThan(buttonY));

        // Verify the 5 circular avatars overlap slightly in a Stack.
        final avatarStack = tester.widget<Stack>(
          find.descendant(
            of: avatarsFinder,
            matching: find.byType(Stack),
          ),
        );
        expect(avatarStack.children.length, equals(5));
        final positions = avatarStack.children
            .whereType<Positioned>()
            .map((p) => p.left!)
            .toList()
          ..sort();
        expect(positions.last, lessThan(170));
        expect(positions[1] - positions[0], lessThan(36));

        // Tap the primary action button and verify callback invocation.
        await tester.tap(buttonFinder);
        await tester.pump();
        expect(tapped, equals(1));
      },
    );

    testWidgets(
      'renders cleanly in light mode inside narrow desktop sidebar width',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(260, 560);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _wrapWithTheme(
            brightness: Brightness.light,
            child: EmptyChatListState(onStartChat: () {}),
          ),
        );

        await tester.pump(const Duration(milliseconds: 700));

        expect(tester.takeException(), isNull);
        expect(
          find.bySemanticsLabel('User profile avatars'),
          findsOneWidget,
        );
        expect(find.text('Start Chat'), findsOneWidget);
        expect(
          find.text('No messages yet — Start the conversation'),
          findsNothing,
        );
      },
    );

    testWidgets(
      'respects disableAnimations and settles immediately',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          _wrapWithTheme(
            disableAnimations: true,
            child: EmptyChatListState(onStartChat: () {}),
          ),
        );

        // Should complete without timing out when animations are disabled.
        await tester.pumpAndSettle();

        expect(
          find.bySemanticsLabel('Friendly waving chat mascot'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('User profile avatars'),
          findsOneWidget,
        );
        expect(find.text('Start Chat'), findsOneWidget);
      },
    );
  });
}
