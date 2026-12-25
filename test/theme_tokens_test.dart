import 'package:cuqter/utils/colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Monochrome AppColors tokens', () {
    test('dark and light mode use neutral monochrome backgrounds and text', () {
      // Dark mode: near-black primary bg, elevated charcoal cards, pure white text
      expect(AppColors.darkBackground, equals(const Color(0xFF0A0A0B)));
      expect(AppColors.darkChatListSurface, equals(const Color(0xFF161618)));
      expect(AppColors.darkTextPrimary, equals(const Color(0xFFFFFFFF)));

      // Light mode: pure white primary bg, soft light gray cards, deep black text
      expect(AppColors.lightBackground, equals(const Color(0xFFFFFFFF)));
      expect(AppColors.lightChatListSurface, equals(const Color(0xFFF4F4F5)));
      expect(AppColors.lightTextPrimary, equals(const Color(0xFF09090B)));

      // Modal surfaces differ from card/scrim backgrounds and expose borders/scrims
      expect(AppColors.modalSurface(true), isNot(equals(AppColors.darkBackground)));
      expect(AppColors.modalBorder(true), equals(AppColors.darkModalBorder));
      expect(AppColors.modalBorder(false), equals(AppColors.lightModalBorder));
      expect(AppColors.modalScrim(true).a, greaterThan(0.5));
      expect(AppColors.modalScrim(false).a, greaterThan(0.4));
    });

    testWidgets('modalDecoration builds solid surface with border and shadow', (
      tester,
    ) async {
      late BoxDecoration darkDeco;
      late BoxDecoration lightDeco;

      await tester.pumpWidget(
        Theme(
          data: ThemeData(brightness: Brightness.dark),
          child: Builder(
            builder: (context) {
              darkDeco = AppColors.modalDecoration(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(darkDeco.color, equals(AppColors.darkModalSurface));
      expect(darkDeco.border, isNotNull);
      expect(darkDeco.boxShadow, isNotEmpty);

      await tester.pumpWidget(
        Theme(
          data: ThemeData(brightness: Brightness.light),
          child: Builder(
            builder: (context) {
              lightDeco = AppColors.modalDecoration(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(lightDeco.color, equals(AppColors.lightModalSurface));
      expect(lightDeco.border, isNotNull);
      expect(lightDeco.boxShadow, isNotEmpty);
    });
  });
}
