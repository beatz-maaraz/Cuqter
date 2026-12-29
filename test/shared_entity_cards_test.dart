import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/widgets/shared_entity_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapWithApp(Widget child, {Brightness brightness = Brightness.dark}) {
  return MaterialApp(
    theme: ThemeData(
      brightness: brightness,
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primaryBrand,
        brightness: brightness,
      ),
    ),
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  group('SharedEntityPayload Unit Tests', () {
    test('SharedContactPayload serializes and parses JSON cleanly', () {
      const original = SharedContactPayload(
        name: 'Arun Kumar',
        phone: '+91 98765 43210',
      );
      final parsed = SharedContactPayload.tryParse(original.toJsonString());
      expect(parsed, isNotNull);
      expect(parsed!.name, equals('Arun Kumar'));
      expect(parsed.phone, equals('+91 98765 43210'));
      expect(parsed.displayLabel, equals('Arun Kumar'));
    });

    test('SharedContactPayload parses pipe fallback format', () {
      final parsed = SharedContactPayload.tryParse('Maya|+91 90000 11111');
      expect(parsed, isNotNull);
      expect(parsed!.name, equals('Maya'));
      expect(parsed.phone, equals('+91 90000 11111'));
    });

    test('SharedUserPayload serializes and parses JSON cleanly', () {
      const original = SharedUserPayload(
        uid: 'u_123',
        name: 'Priya Sharma',
        username: 'priya_s',
        bio: 'Designer',
        profilepic: 'https://example.com/p.png',
      );
      final parsed = SharedUserPayload.tryParse(original.toJsonString());
      expect(parsed, isNotNull);
      expect(parsed!.uid, equals('u_123'));
      expect(parsed.name, equals('Priya Sharma'));
      expect(parsed.username, equals('priya_s'));
      expect(parsed.bio, equals('Designer'));
      expect(parsed.displayLabel, equals('@priya_s'));
    });
  });

  group('SharedEntityCard Widget Tests', () {
    testWidgets('SharedContactBubbleCard shows name, phone number, Copy and Call', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapWithApp(
          const SharedContactBubbleCard(
            contact: SharedContactPayload(
              name: 'Arun Kumar',
              phone: '+91 98765 43210',
            ),
            isMe: true,
            timeText: '10:30 AM',
            isRead: true,
          ),
        ),
      );

      expect(find.text('Arun Kumar'), findsOneWidget);
      expect(find.text('+91 98765 43210'), findsOneWidget);
      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Call'), findsOneWidget);
      expect(find.text('Contact'), findsOneWidget);
    });

    testWidgets('SharedUserBubbleCard shows account info and handles View Profile tap', (
      tester,
    ) async {
      var viewed = 0;
      await tester.pumpWidget(
        _wrapWithApp(
          SharedUserBubbleCard(
            user: const SharedUserPayload(
              uid: 'u_123',
              name: 'Priya Sharma',
              username: 'priya_s',
            ),
            isMe: false,
            timeText: '10:31 AM',
            isRead: false,
            onViewProfile: () => viewed++,
          ),
        ),
      );

      expect(find.text('Priya Sharma'), findsOneWidget);
      expect(find.text('@priya_s'), findsOneWidget);
      expect(find.text('View Profile'), findsOneWidget);
      expect(find.text('Cuqter User'), findsOneWidget);

      await tester.tap(find.text('View Profile'));
      await tester.pump();
      expect(viewed, equals(1));
    });

    testWidgets('ShareContactBottomSheet validates and submits contact payload', (
      tester,
    ) async {
      SharedContactPayload? sent;
      await tester.pumpWidget(
        _wrapWithApp(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                showModalBottomSheet<void>(
                  context: context,
                  builder: (_) => ShareContactBottomSheet(
                    onSend: (payload) => sent = payload,
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // Empty submit shows validation error.
      await tester.tap(find.text('Send Contact'));
      await tester.pump();
      expect(find.text('Please enter a contact name'), findsOneWidget);
      expect(sent, isNull);

      // Valid submit sends payload and dismisses sheet.
      await tester.enterText(find.byType(TextField).at(0), 'Arun Kumar');
      await tester.enterText(find.byType(TextField).at(1), '+91 98765 43210');
      await tester.tap(find.text('Send Contact'));
      await tester.pumpAndSettle();

      expect(sent, isNotNull);
      expect(sent!.name, equals('Arun Kumar'));
      expect(sent!.phone, equals('+91 98765 43210'));
    });
  });
}
