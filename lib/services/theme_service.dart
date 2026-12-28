import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// Holds the app theme choice. The choice is saved in the user's profile
/// document, so it stays after the app is closed and opened again.
class ThemeService {
  ThemeService._();

  static final ThemeService instance = ThemeService._();

  final ValueNotifier<ThemeMode> mode = ValueNotifier<ThemeMode>(ThemeMode.dark);

  bool get isLight => mode.value == ThemeMode.light;

  static ThemeMode _parse(String? value) {
    return value == 'light' ? ThemeMode.light : ThemeMode.dark;
  }

  /// Load the saved theme for the signed-in user. Falls back to dark on error.
  Future<void> loadForUser(String uid) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      final data = doc.data();
      if (data == null) return;
      mode.value = _parse(data['themeMode']?.toString());
    } catch (e) {
      debugPrint('Theme load failed: $e');
    }
  }

  void reset() {
    mode.value = ThemeMode.dark;
  }

  /// Change the theme and save it. The theme changes at once. If saving fails,
  /// the error is passed to the caller so it can show a message.
  Future<void> setLightMode(String uid, bool light) async {
    mode.value = light ? ThemeMode.light : ThemeMode.dark;

    if (uid.isEmpty) return;

    await FirebaseFirestore.instance.collection('users').doc(uid).set(
      {'themeMode': light ? 'light' : 'dark'},
      SetOptions(merge: true),
    );
  }
}
