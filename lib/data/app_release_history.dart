/// Represents a single parsed "What's New" bullet item.
class ParsedReleaseNoteItem {
  final String? emoji;
  final String text;

  const ParsedReleaseNoteItem({this.emoji, required this.text});
}

final RegExp _emojiTokenPattern = RegExp(
  r'(?:[\u{1F000}-\u{1FAFF}\u{2300}-\u{27BF}\u{2B00}-\u{2BFF}\u{203C}\u{2049}\u{2122}\u{2139}\u{3030}\u{303D}\u{3297}\u{3299}])(?:\uFE0F|\u200D(?:[\u{1F000}-\u{1FAFF}\u{2300}-\u{27BF}\u{2B00}-\u{2BFF}]))*',
  unicode: true,
);

/// Splits a single raw line so that every emoji token begins its own segment.
/// Handles both newline-separated notes and single-line Remote Config strings
/// where items are separated by spaces or directly follow punctuation
/// (e.g. `finishes.🔒 Dedicated Update Screen`).
List<String> splitWhatsNewByEmoji(String rawLine) {
  final trimmed = rawLine.trim();
  if (trimmed.isEmpty) return const [];

  final matches = _emojiTokenPattern.allMatches(trimmed).toList();
  if (matches.isEmpty) return [trimmed];

  final segments = <String>[];

  // Keep any plain heading/text that appears before the first emoji.
  final prefix = trimmed.substring(0, matches.first.start).trim();
  if (prefix.isNotEmpty) {
    segments.add(prefix);
  }

  for (int i = 0; i < matches.length; i++) {
    final start = matches[i].start;
    final end = (i + 1 < matches.length)
        ? matches[i + 1].start
        : trimmed.length;
    final segment = trimmed.substring(start, end).trim();
    if (segment.isNotEmpty) {
      segments.add(segment);
    }
  }

  return segments;
}

/// Parses a raw multiline string or list of strings into structured
/// [ParsedReleaseNoteItem] items, detecting leading emojis (including variation
/// selectors / ZWJ sequences), splitting inline emoji-delimited items into
/// separate bullet points, and cleaning leading bullet prefixes.
List<ParsedReleaseNoteItem> parseWhatsNewNotes(Object? input) {
  final List<String> rawLines;
  if (input is String) {
    rawLines = input
        .split(RegExp(r'\r?\n'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  } else if (input is List) {
    rawLines = input
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  } else {
    rawLines = const [];
  }

  final lines = <String>[
    for (final line in rawLines) ...splitWhatsNewByEmoji(line),
  ];

  if (lines.isEmpty) {
    return const [
      ParsedReleaseNoteItem(text: 'Bug fixes and performance improvements'),
    ];
  }

  final bulletPrefix = RegExp(r'^(?:[-*•]\s*)+');
  final leadingEmoji = RegExp(
    r'^((?:[\u{1F000}-\u{1FAFF}\u{2300}-\u{27BF}\u{2B00}-\u{2BFF}\u{203C}\u{2049}\u{2122}\u{2139}\u{3030}\u{303D}\u{3297}\u{3299}])(?:\uFE0F|\u200D(?:[\u{1F000}-\u{1FAFF}\u{2300}-\u{27BF}\u{2B00}-\u{2BFF}]))*)\s*(.*)$',
    unicode: true,
  );

  return lines.map((raw) {
    final cleaned = raw.replaceFirst(bulletPrefix, '').trim();
    final match = leadingEmoji.firstMatch(cleaned);
    if (match != null) {
      final emoji = match.group(1)?.trim();
      final rest = (match.group(2) ?? '').trim();
      if (rest.isNotEmpty) {
        return ParsedReleaseNoteItem(emoji: emoji, text: rest);
      }
      return ParsedReleaseNoteItem(emoji: emoji, text: cleaned);
    }
    return ParsedReleaseNoteItem(text: cleaned);
  }).toList();
}

/// Represents a single version entry in Cuqter's release history.
class AppReleaseEntry {
  final String version;
  final String date;
  final List<String> changes;

  const AppReleaseEntry({
    required this.version,
    required this.date,
    required this.changes,
  });
}

/// Static release history displayed in the post-install "What's New" dialog
/// and the Settings → App Update page.
const List<AppReleaseEntry> kAppReleaseHistory = [
  AppReleaseEntry(
    version: '1.5.125',
    date: 'Dec 2026',
    changes: [
      'Dedicated locked in-app update screen with live APK download progress',
      'App-private update storage under Cuqter/UpdateApp and one-tap install',
      'Smoothed emoji picker, keyboard-matched height, and rounded top corners',
      'Upgraded voice recording waveform and animated discard control',
      'Added Private / Public profile toggle and live Private badge',
      'New Two-Step Verification gating and post-login loading experience',
      'Strict horizontal axis-locked swiping on main navigation tabs',
    ],
  ),
  AppReleaseEntry(
    version: '1.5.116',
    date: 'Dec 2026',
    changes: [
      'Refined monochrome Dark and Light mode design tokens across all screens',
      'Responsive density-independent (dp/sp) layout sizing for all devices',
      'Added compact unified switches and appearance customization options',
      'Improved call screen stability, active call banner, and speaker controls',
    ],
  ),
  AppReleaseEntry(
    version: '1.5.105',
    date: 'Nov 2026',
    changes: [
      'Storage & data cleanup suggestions with category file viewer',
      'Firebase Remote Config real-time update detection',
      'Enhanced notification routing and background stability',
    ],
  ),
];
