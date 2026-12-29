import 'dart:async' show unawaited;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cuqter/utils/colors.dart';

class ThemeProvider extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.system;
  Color _primaryColor = AppColors.accentMonochromeLight;
  bool _statusInNavigation = false;
  bool _showNavigationLabels = true;
  bool _showFriendsAlphabet = true;
  bool _onlyShowOnGroupLabel = false;
  SharedPreferences? _prefs;
  int _persistGen = 0;

  ThemeProvider() {
    _loadTheme();
  }

  ThemeMode get themeMode => _themeMode;
  Color get primaryColor => _primaryColor;
  bool get statusInNavigation => _statusInNavigation;
  bool get showNavigationLabels => _showNavigationLabels;
  bool get showFriendsAlphabet => _showFriendsAlphabet;
  bool get onlyShowOnGroupLabel => _onlyShowOnGroupLabel;

  bool get isDarkMode => _themeMode == ThemeMode.dark;

  Future<SharedPreferences> _getPrefs() async =>
      _prefs ??= await SharedPreferences.getInstance();

  void _schedulePersistInt(String key, int value) {
    final gen = ++_persistGen;
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 340), () async {
        if (gen != _persistGen) return;
        try {
          final prefs = await _getPrefs();
          await prefs.setInt(key, value);
        } catch (_) {}
      }),
    );
  }

  void _schedulePersistBool(String key, bool value) {
    final gen = ++_persistGen;
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 340), () async {
        if (gen != _persistGen) return;
        try {
          final prefs = await _getPrefs();
          await prefs.setBool(key, value);
        } catch (_) {}
      }),
    );
  }

  Future<void> _loadTheme() async {
    try {
      final prefs = await _getPrefs();
      final prevMode = _themeMode;
      final prevColor = _primaryColor;
      final prevStatusInNav = _statusInNavigation;
      final prevShowNavLabels = _showNavigationLabels;
      final prevShowFriendsAlphabet = _showFriendsAlphabet;

      final themeIndex = prefs.getInt('theme_mode');
      if (themeIndex != null &&
          themeIndex >= 0 &&
          themeIndex < ThemeMode.values.length) {
        _themeMode = ThemeMode.values[themeIndex];
      }

      final colorHex = prefs.getInt('theme_primary_color');
      // Migrate legacy violet accent (0xFF8B5CF6) to refined monochrome
      if (colorHex != null && colorHex != 0xFF8B5CF6) {
        _primaryColor = Color(colorHex);
      }

      final statusInNav = prefs.getBool('status_in_navigation');
      if (statusInNav != null) {
        _statusInNavigation = statusInNav;
      }

      final showNavLabels = prefs.getBool('show_navigation_labels');
      if (showNavLabels != null) {
        _showNavigationLabels = showNavLabels;
      }

      final showFriendsAlphabet = prefs.getBool('show_friends_alphabet');
      if (showFriendsAlphabet != null) {
        _showFriendsAlphabet = showFriendsAlphabet;
      }

      final onlyShowOnGroupLabel = prefs.getBool('only_show_on_group_label');
      final prevOnlyShowOnGroupLabel = _onlyShowOnGroupLabel;
      if (onlyShowOnGroupLabel != null) {
        _onlyShowOnGroupLabel = onlyShowOnGroupLabel;
      }

      if (_themeMode != prevMode ||
          _primaryColor != prevColor ||
          _statusInNavigation != prevStatusInNav ||
          _showNavigationLabels != prevShowNavLabels ||
          _showFriendsAlphabet != prevShowFriendsAlphabet ||
          _onlyShowOnGroupLabel != prevOnlyShowOnGroupLabel) {
        notifyListeners();
      }
    } catch (e) {
      // SharedPreferences might fail to initialize in some environments, ignore gracefully
    }
  }

  Future<void> setStatusInNavigation(bool value) async {
    if (_statusInNavigation == value) return;
    _statusInNavigation = value;
    notifyListeners();
    _schedulePersistBool('status_in_navigation', value);
  }

  Future<void> setShowNavigationLabels(bool value) async {
    if (_showNavigationLabels == value) return;
    _showNavigationLabels = value;
    notifyListeners();
    _schedulePersistBool('show_navigation_labels', value);
  }

  Future<void> setShowFriendsAlphabet(bool value) async {
    if (_showFriendsAlphabet == value) return;
    _showFriendsAlphabet = value;
    notifyListeners();
    _schedulePersistBool('show_friends_alphabet', value);
  }

  Future<void> setOnlyShowOnGroupLabel(bool value) async {
    if (_onlyShowOnGroupLabel == value) return;
    _onlyShowOnGroupLabel = value;
    notifyListeners();
    _schedulePersistBool('only_show_on_group_label', value);
  }

  Future<void> toggleTheme(bool isOn) async {
    final nextMode = isOn ? ThemeMode.dark : ThemeMode.light;
    await setThemeMode(nextMode);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    _schedulePersistInt('theme_mode', mode.index);
  }

  Future<void> updatePrimaryColor(Color color) async {
    if (_primaryColor == color) return;
    _primaryColor = color;
    notifyListeners();
    _schedulePersistInt('theme_primary_color', color.toARGB32());
  }
}
