import 'package:url_launcher/url_launcher.dart';

/// اتصال وواتساب من جوه التطبيق.
class ContactActions {
  ContactActions._();

  static String _digits(String phone) =>
      phone.replaceAll(RegExp(r'[^0-9+]'), '');

  /// رقم واتساب بالصيغة الدولية (مصر افتراضيًا): 01xxxxxxxxx -> 201xxxxxxxxx
  static String? whatsAppNumber(String phone) {
    var d = _digits(phone);
    if (d.startsWith('+')) d = d.substring(1);
    if (d.startsWith('00')) d = d.substring(2);
    if (d.startsWith('01') && d.length == 11) d = '2$d';
    if (d.startsWith('1') && d.length == 10) d = '20$d';
    return d.length >= 10 ? d : null;
  }

  static bool canCall(String phone) => _digits(phone).length >= 6;

  static Future<bool> call(String phone) async {
    final digits = _digits(phone);
    if (digits.isEmpty) return false;
    try {
      return await launchUrl(Uri(scheme: 'tel', path: digits));
    } catch (_) {
      return false;
    }
  }

  /// يفتح واتساب على رقم المخدوم والرسالة مكتوبة جاهزة.
  /// لو الرقم مش صالح، بيفتح واتساب يختار هو مين يبعتله.
  static Future<bool> whatsApp(String phone, String message) async {
    final number = whatsAppNumber(phone);
    final text = Uri.encodeComponent(message);
    final uri = Uri.parse(number == null
        ? 'https://wa.me/?text=$text'
        : 'https://wa.me/$number?text=$text');
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
