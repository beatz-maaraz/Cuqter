import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpViewport(
    WidgetTester tester, {
    required Size size,
    double textScale = 1.0,
    required void Function(BuildContext context) verify,
  }) async {
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Builder(
            builder: (context) {
              verify(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
  }

  group('Responsive dp/sp & sizing helpers', () {
    testWidgets('scales down gently on compact 320dp phone without shrinking too far',
        (tester) async {
      await pumpViewport(
        tester,
        size: const Size(320, 568),
        verify: (context) {
          // 320 / 390 = 0.82 -> clamped to 0.86 for dp, 0.90 for sp
          expect(context.dp(100), closeTo(86.0, 0.01));
          expect(context.sp(20), closeTo(18.0, 0.01));
          expect(context.isCompactScreen, isTrue);
          expect(context.isTabletOrWider, isFalse);
          expect(
            Responsive.bubbleMaxWidth(context, 320),
            closeTo(320 * 0.78, 0.01),
          );
        },
      );
    });

    testWidgets('uses 1.0 baseline on 390dp standard phone', (tester) async {
      await pumpViewport(
        tester,
        size: const Size(390, 844),
        verify: (context) {
          expect(context.dp(16), closeTo(16.0, 0.01));
          expect(context.sp(15), closeTo(15.0, 0.01));
          expect(context.isCompactScreen, isFalse);
          expect(context.isTabletOrWider, isFalse);
        },
      );
    });

    testWidgets('caps dp/sp growth and bubble width on tablet/desktop screens',
        (tester) async {
      await pumpViewport(
        tester,
        size: const Size(1280, 800),
        verify: (context) {
          // shortestSide 800 / 390 > 1.10 -> clamped to 1.10 (dp) and 1.08 (sp)
          expect(context.dp(100), closeTo(110.0, 0.01));
          expect(context.sp(20), closeTo(21.6, 0.01));
          expect(context.isTabletOrWider, isTrue);
          expect(context.isDesktopWidth, isTrue);
          // Bubble max width is capped at 520dp even on wide viewports
          expect(Responsive.bubbleMaxWidth(context, 1000), equals(520.0));
        },
      );
    });

    testWidgets('clamps extreme text scaling and keeps dialogs within viewport',
        (tester) async {
      await pumpViewport(
        tester,
        size: const Size(320, 480),
        textScale: 2.0,
        verify: (context) {
          final clamped = context.clampedTextScaler(maxScale: 1.15);
          expect(clamped.scale(10), closeTo(11.5, 0.01));

          final dialogBox = Responsive.dialogConstraints(
            context,
            maxWidth: 420,
            maxHeightFraction: 0.85,
          );
          expect(dialogBox.maxWidth, lessThanOrEqualTo(320 * 0.92));
          expect(dialogBox.maxHeight, closeTo(480 * 0.85, 0.01));
        },
      );
    });
  });
}
