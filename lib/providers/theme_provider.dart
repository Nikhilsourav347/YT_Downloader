import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeProvider extends ChangeNotifier {
  static const String _themeKey = 'theme_mode';

  ThemeMode _themeMode = ThemeMode.dark; // Default to dark

  ThemeMode get themeMode => _themeMode;

  ThemeProvider() {
    _initializeAsync();
  }

  /// Initialize theme asynchronously - called from constructor
  void _initializeAsync() {
    _loadTheme().catchError((e) {
      debugPrint('[ThemeProvider] Error loading theme: $e');
      _themeMode = ThemeMode.dark;
      notifyListeners();
    });
  }

  Future<void> _loadTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final themeIndex = prefs.getInt(_themeKey);
      if (themeIndex != null) {
        // Validate index is within bounds (0, 1, 2 for system, light, dark)
        if (themeIndex >= 0 && themeIndex < ThemeMode.values.length) {
          _themeMode = ThemeMode.values[themeIndex];
        } else {
          debugPrint(
            '[ThemeProvider] Invalid theme index: $themeIndex, using default',
          );
          _themeMode = ThemeMode.dark;
        }
      }
      // If null (first launch), keep as ThemeMode.dark
      notifyListeners();
    } catch (e) {
      debugPrint('[ThemeProvider] Error loading theme: $e');
      _themeMode = ThemeMode.dark;
      notifyListeners();
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_themeKey, mode.index);
  }
}
