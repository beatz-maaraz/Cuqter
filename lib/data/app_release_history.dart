/// Represents a single parsed "What's New" bullet item.
class ParsedReleaseNoteItem {
  final String? emoji;
  final String text;

  const ParsedReleaseNoteItem({this.emoji, required this.text});
}

/// Parses a raw multiline string or list of strings into structured
/// [ParsedReleaseNoteItem] items, detecting leading emojis (including variation
/// selectors / ZWJ sequences) and cleaning leading bullet prefixes.
List<ParsedReleaseNoteItem> parseWhatsNewNotes(Object? input) {
  final List<String> lines;
  if (input is String) {
    lines = input
        .split(RegExp(r'\r?\n'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  } else if (input is List) {
    lines = input
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  } else {
    lines = const [];
  }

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
