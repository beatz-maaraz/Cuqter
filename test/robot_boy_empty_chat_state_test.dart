import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/widgets/robot_boy_empty_chat_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapWithApp({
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
  group('RobotBoyEmptyChatState Widget Tests', () {
    testWidgets(
      'plays neutral-to-wave intro sequence and triggers onPromptTap',
      (WidgetTester tester) async {
        var promptTapped = 0;

        await tester.pumpWidget(
          _wrapWithApp(
            child: RobotBoyEmptyChatState(
              onPromptTap: () => promptTapped++,
            ),
          ),
        );

        // Neutral stance phase -> raising arm -> waving -> settled idle.
        await tester.pump(const Duration(milliseconds: 280));
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump(const Duration(milliseconds: 900));
        await tester.pump(const Duration(milliseconds: 1400));

        expect(
          find.bySemanticsLabel('Friendly robot boy mascot waving hello'),
          findsOneWidget,
        );
        expect(find.text('Say hello to connect!'), findsOneWidget);

        await tester.tap(find.text('Say hello to connect!'));
        await tester.pump();
        expect(promptTapped, equals(1));
      },
    );

    testWidgets(
      'transitions smoothly when typing and sending states change',
      (WidgetTester tester) async {
        var isTyping = false;
        var isSending = false;
        late StateSetter updateState;

        await tester.pumpWidget(
          _wrapWithApp(
            child: StatefulBuilder(
              builder: (context, setState) {
                updateState = setState;
                return RobotBoyEmptyChatState(
                  isTyping: isTyping,
                  isSending: isSending,
                );
              },
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 1400));
        expect(find.text('Say hello to connect!'), findsOneWidget);

        // User begins typing.
        updateState(() => isTyping = true);
        await tester.pump(const Duration(milliseconds: 180));
        await tester.pump(const Duration(milliseconds: 240));
        expect(find.text('Go ahead, send it!'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // User sends the first message.
        updateState(() {
          isTyping = false;
          isSending = true;
        });
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump(const Duration(milliseconds: 250));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'renders cleanly in light mode on narrow viewport and honors disableAnimations',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(280, 460);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _wrapWithApp(
            brightness: Brightness.light,
            disableAnimations: true,
            child: const RobotBoyEmptyChatState(),
          ),
        );

        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Say hello to connect!'), findsOneWidget);
        expect(
          find.bySemanticsLabel('Friendly robot boy mascot waving hello'),
          findsOneWidget,
        );
      },
    );
  });
}
