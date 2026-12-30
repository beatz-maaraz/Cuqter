import 'package:cuqter/utils/chat_labels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('chat_labels helpers', () {
    test('normalizeChatLabel trims and collapses internal whitespace', () {
      expect(normalizeChatLabel('   Best   Friends  '), equals('Best Friends'));
      expect(normalizeChatLabel('   '), isEmpty);
    });

    test('parseUserLabels merges chat_labels and legacy favorite_contacts', () {
      final data = <String, dynamic>{
        'favorite_contacts': ['u1'],
        'chat_labels': {
          'u1': ['Work', '  Work  ', 'Friends'],
          'u2': ['Family'],
        },
      };

      expect(parseUserLabels(data, 'u1'), equals(['Favorites', 'Work', 'Friends']));
      expect(parseUserLabels(data, 'u2'), equals(['Family']));
      expect(parseUserLabels(data, 'u3'), isEmpty);

      expect(userHasLabel(data, 'u1', 'favorites'), isTrue);
      expect(userHasLabel(data, 'u1', 'WORK'), isTrue);
      expect(userHasLabel(data, 'u2', 'favorites'), isFalse);
    });

    test('collectAvailableLabels and collectFilterableCustomLabels deduplicate', () {
      final data = <String, dynamic>{
        'custom_labels': ['Clients', 'work', 'VIP'],
        'chat_labels': {
          'u1': ['College', 'Friends'],
        },
      };

      final all = collectAvailableLabels(data);
      expect(
        all,
        equals([
          'Favorites',
          'Groups',
          'Friends',
          'Family',
          'Work',
          'Clients',
          'VIP',
          'College',
        ]),
      );

      final filterable = collectFilterableCustomLabels(data);
      expect(filterable.contains('Favorites'), isFalse);
      expect(
        filterable,
        equals([
          'Groups',
          'Friends',
          'Family',
          'Work',
          'Clients',
          'VIP',
          'College',
        ]),
      );
    });

    test('iconForChatLabel returns expected icons for preset and custom labels', () {
      expect(iconForChatLabel('Favorites', selected: true), equals(Icons.favorite_rounded));
      expect(iconForChatLabel('Favorites', selected: false), equals(Icons.favorite_border_rounded));
      expect(iconForChatLabel('Friends', selected: true), equals(Icons.people_rounded));
      expect(iconForChatLabel('Family', selected: false), equals(Icons.home_outlined));
      expect(iconForChatLabel('Work', selected: true), equals(Icons.work_rounded));
      expect(iconForChatLabel('CustomTag', selected: false), equals(Icons.label_outline_rounded));
    });
  });
}
