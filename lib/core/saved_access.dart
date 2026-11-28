import 'dart:async';

import 'package:absence_management/core/push_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum SavedAccessType { classCode, adminCode }

/// بيحفظ آخر كود (فصل أو أمين اجتماع) دخل بيه الخادم،
/// علشان التطبيق يفتح على الفصل علطول من غير ما يكتب الكود تاني.
class SavedAccess {
  final SavedAccessType type;
  final String code;

  const SavedAccess(this.type, this.code);

  static const String _typeKey = 'saved_access_type';
  static const String _codeKey = 'saved_access_code';

  static Future<void> save(SavedAccessType type, String code) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_typeKey, type.name);
      await prefs.setString(_codeKey, code);
    } catch (_) {}
  }

  static Future<SavedAccess?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final typeName = prefs.getString(_typeKey);
    final code = prefs.getString(_codeKey);
    if (typeName == null || code == null || code.isEmpty) return null;
    final type = typeName == SavedAccessType.adminCode.name
        ? SavedAccessType.adminCode
        : SavedAccessType.classCode;
    return SavedAccess(type, code);
  }

  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_typeKey);
      await prefs.remove(_codeKey);
    } catch (_) {}
    // الخادم خرج من الفصل: مايستلمش إشعارات الفصل ده على الموبايل تاني.
    unawaited(PushService.instance.clearGroup('class'));
  }
}
