/// توحيد أسماء الكنايس (علشان "أبي سيفين" و"ابي سيفين" يبقوا كنيسة واحدة)
/// ومعرّفات المستندات المبنية عليها.
String normalizeChurchName(String name) {
  var n = name.trim();
  n = n.replaceAll(RegExp(r'[إأآ]'), 'ا');
  n = n.replaceAll(RegExp(r'[ؤ]'), 'و');
  n = n.replaceAll(RegExp(r'[يى]'), 'ي');
  n = n.replaceAll(RegExp(r'[ه]'), 'ة');
  n = n.replaceAll(RegExp(r'[_\-]'), ' ');
  n = n.replaceAll(RegExp(r'\s+'), ' ');
  return n.toLowerCase();
}

/// معرّف مستند آمن (Firestore مابيقبلش "/" في المعرّف).
String safeDocId(String value) {
  final v = value.trim().replaceAll('/', '_');
  return v.isEmpty ? '_' : v;
}

/// معرّف الكنيسة = اسمها بعد التوحيد.
String churchIdFor(String churchName) {
  final n = normalizeChurchName(churchName);
  return n.isEmpty ? 'بدون كنيسة' : safeDocId(n);
}

/// كود الاجتماع ينفع يبقى معرّف مستند؟
bool isValidMeetingCode(String code) {
  final c = code.trim();
  return c.isNotEmpty && !c.contains('/') && c != '.' && c != '..';
}
