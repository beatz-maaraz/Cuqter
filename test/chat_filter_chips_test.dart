import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/widgets/chat_filter_chips.dart';
import 'package:cuqter/widgets/empty_chat_list_state.dart';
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
      child: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  group('ChatFilterChips Widget Tests', () {
    testWidgets(
      'renders All, Unread, Groups, and Calls chips with All selected by default',
      (WidgetTester tester) async {
        var selected = ChatFilter.all;

        await tester.pumpWidget(
          _wrapWithApp(
            child: StatefulBuilder(
              builder: (context, setState) {
                return ChatFilterChips(
                  selectedFilter: selected,
                  onSelected: (filter) => setState(() => selected = filter),
                );
              },
            ),
          ),
        );

        expect(find.text('All'), findsOneWidget);
        expect(find.text('Unread'), findsOneWidget);
        expect(find.text('Groups'), findsOneWidget);
        expect(find.text('Calls'), findsOneWidget);

        // Active chip has accentHighlight background in dark mode.
        final allContainer = tester.widget<AnimatedContainer>(
          find.ancestor(
            of: find.text('All'),
            matching: find.byType(AnimatedContainer),
          ),
        );
        final allDecoration = allContainer.decoration as BoxDecoration;
        expect(allDecoration.color, equals(AppColors.accentHighlight));

        // Tap Unread and verify selection switches.
        await tester.tap(find.text('Unread'));
        await tester.pumpAndSettle();
        expect(selected, equals(ChatFilter.unread));

        final unreadContainer = tester.widget<AnimatedContainer>(
          find.ancestor(
            of: find.text('Unread'),
            matching: find.byType(AnimatedContainer),
          ),
        );
        final unreadDecoration = unreadContainer.decoration as BoxDecoration;
        expect(unreadDecoration.color, equals(AppColors.accentHighlight));

        // Tap Groups and Calls.
        await tester.tap(find.text('Groups'));
        await tester.pumpAndSettle();
        expect(selected, equals(ChatFilter.groups));

        await tester.tap(find.text('Calls'));
        await tester.pumpAndSettle();
        expect(selected, equals(ChatFilter.calls));
      },
    );

    testWidgets(
      'scrolls horizontally without overflow on narrow desktop sidebar width',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(260, 480);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        ChatFilter? tapped;
        await tester.pumpWidget(
          _wrapWithApp(
            brightness: Brightness.light,
            child: ChatFilterChips(
              selectedFilter: ChatFilter.all,
              onSelected: (filter) => tapped = filter,
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(SingleChildScrollView), findsOneWidget);

        // Scroll horizontally to bring Calls into view and tap it.
        await tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(-400, 0),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Calls'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Calls'));
        await tester.pump();
        expect(tapped, equals(ChatFilter.calls));
      },
    );

    testWidgets(
      'displays filter-specific message in EmptyChatListState with mascot',
      (WidgetTester tester) async {
        for (final filter in ChatFilter.values) {
          await tester.pumpWidget(
            _wrapWithApp(
              disableAnimations: true,
              child: EmptyChatListState(
                onStartChat: () {},
                message: filter.emptyStateMessage,
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text(filter.emptyStateMessage), findsOneWidget);
          expect(
            find.bySemanticsLabel('Friendly waving chat mascot'),
            findsOneWidget,
          );
          expect(find.text('Start Chat'), findsOneWidget);
        }
      },
    );
  });
}
