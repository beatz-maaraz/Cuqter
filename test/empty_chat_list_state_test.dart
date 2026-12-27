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
        seedColor: AppColors.interactiveFocus,
        brightness: brightness,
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
      'renders animated mascot, heading, and Start Chat button in dark mode',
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

        expect(
          find.text('No messages yet — Start the conversation'),
          findsOneWidget,
        );
        expect(find.text('Start Chat'), findsOneWidget);
        expect(
          find.bySemanticsLabel('Friendly waving chat mascot'),
          findsOneWidget,
        );

        // Tap the primary action button and verify callback invocation.
        await tester.tap(find.text('Start Chat'));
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
          find.text('No messages yet — Start the conversation'),
          findsOneWidget,
        );
        expect(find.text('Start Chat'), findsOneWidget);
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
          find.text('No messages yet — Start the conversation'),
          findsOneWidget,
        );
        expect(find.text('Start Chat'), findsOneWidget);
      },
    );
  });
}
