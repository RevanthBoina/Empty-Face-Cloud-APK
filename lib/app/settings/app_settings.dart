import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettings extends ChangeNotifier {
  AppSettings(this._preferences)
      : _themeMode = ThemeMode.values.firstWhere(
          (mode) => mode.name == _preferences.getString(_themeKey),
          orElse: () => ThemeMode.light,
        ),
        _hasCompletedIntroduction =
            _preferences.getBool(_introKey) ?? false;

  static const _themeKey = 'appearance.theme_mode';
  static const _introKey = 'onboarding.introduction_complete';
  final SharedPreferences _preferences;
  ThemeMode _themeMode;
  bool _hasCompletedIntroduction;

  bool get hasCompletedIntroduction => _hasCompletedIntroduction;

  ThemeMode get themeMode => _themeMode;

  Future<void> setThemeMode(ThemeMode value) async {
    _themeMode = value;
    await _preferences.setString(_themeKey, value.name);
    notifyListeners();
  }

  Future<void> completeIntroduction() async {
    await _preferences.setBool(_introKey, true);
    _hasCompletedIntroduction = true;
    notifyListeners();
  }
}
