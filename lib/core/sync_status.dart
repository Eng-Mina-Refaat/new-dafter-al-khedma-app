import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// متابعة التعديلات اللي اتعملت على الجهاز ولسه مارفعتش على السيرفر
/// (مثلًا تسجيل حضور من غير نت). Firestore بيحفظها على الجهاز وبيرفعها
/// لوحده أول ما النت يرجع — الكلاس ده بس بيعرّف الخادم بحالتها.
class SyncStatus extends ChangeNotifier {
  SyncStatus._();
  static final SyncStatus instance = SyncStatus._();

  /// المخدومين اللي ليهم تعديلات لسه مارفعتش (studentId).
  final Set<String> _pending = <String>{};
  int _generation = 0;
  bool _justSynced = false;

  Set<String> get pending => Set.unmodifiable(_pending);
  bool get hasPending => _pending.isNotEmpty;
  int get pendingCount => _pending.length;

  /// true لفترة قصيرة بعد ما كل التعديلات اترفعت (لعرض "تم الرفع ✓").
  bool get justSynced => _justSynced;

  bool isPending(String studentId) => _pending.contains(studentId);

  /// بيتنادى قبل أي كتابة على بيانات مخدوم.
  void track(String studentId) {
    _pending.add(studentId);
    _justSynced = false;
    notifyListeners();
    _waitForServer();
  }

  Future<void> _waitForServer() async {
    final generation = ++_generation;
    try {
      // بتخلص لما كل الكتابات اللي اتعملت لحد دلوقتي توصل للسيرفر.
      await FirebaseFirestore.instance.waitForPendingWrites();
    } catch (_) {
      return;
    }
    // لو حصلت كتابة أحدث، الانتظار بتاعها هو اللي هيمسح القائمة.
    if (generation != _generation) return;
    _pending.clear();
    _justSynced = true;
    notifyListeners();
    await Future<void>.delayed(const Duration(seconds: 4));
    if (generation == _generation && _justSynced) {
      _justSynced = false;
      notifyListeners();
    }
  }
}
