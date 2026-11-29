import 'dart:math';
import 'dart:async';
import 'package:absence_management/core/current_servant.dart';
import 'package:absence_management/core/secondary_auth.dart';
import 'package:absence_management/core/sync_status.dart';
import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/models/audit_log_model.dart';
import 'package:absence_management/data/models/makhdom_activity_model.dart';
import 'package:absence_management/data/repo/audit_repository.dart';
import 'package:absence_management/data/repo/notification_repository.dart';
import 'package:absence_management/data/repo/access_repository.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class StudentRepository {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final AuditRepository _audit = AuditRepository();

  /// اسم الفصل المختصر (مثال: "أولى اولاد") للاستخدام في نصوص سجل العمليات.
  Future<String> _classLabel(String classId) async {
    try {
      var doc = await _firestore
          .collection('classes')
          .doc(classId)
          .get(const GetOptions(source: Source.cache));
      if (!doc.exists) {
        doc = await _firestore
            .collection('classes')
            .doc(classId)
            .get()
            .timeout(const Duration(seconds: 3));
      }
      final data = doc.data();
      if (data == null) return classId;
      final model = ClassModel.fromMap(data, classId);
      return model.shortName.isNotEmpty ? model.shortName : model.className;
    } catch (_) {
      return classId;
    }
  }

  /// نقاط الكروت المحفوظة في الفصل (قراءة فقط، ولو مش موجودة بترجع فاضية).
  Future<Map<String, int>> getCardPoints(String classId) async {
    try {
      final classDoc =
          await _firestore.collection('classes').doc(classId).get();
      return ClassModel.parseCardPoints(classDoc.data()?['cardPoints']);
    } catch (_) {
      return {};
    }
  }

  /// عدد المخدومين الفعلي في الفصل (قراءة خفيفة بدون تحميل البيانات).
  Future<int> countStudents(String classId) async {
    final snapshot = await _firestore
        .collection('classes')
        .doc(classId)
        .collection('students')
        .count()
        .get();
    return snapshot.count ?? 0;
  }

  // ───────────── تحميل سريع لمخدومين عدة فصول (للتقارير والإحصائيات) ─────────────

  /// كاش قصير في الذاكرة لمخدومين كل فصل، علشان صفحات التقارير والمقارنات
  /// وإحصائيات الاجتماع ماتحملش نفس البيانات تاني كل مرة تتفتح.
  static final Map<String, ({DateTime at, List<StudentModel> students})>
      _studentsCache = {};
  static const Duration _studentsCacheTtl = Duration(seconds: 90);

  /// بيمسح الكاش (لفصل واحد أو كله). بيتنادى تلقائيًا مع أي تعديل في المخدومين.
  static void invalidateStudentsCache([String? classId]) {
    if (classId == null) {
      _studentsCache.clear();
    } else {
      _studentsCache.remove(classId);
    }
  }

  /// بيحمّل مخدومين كذا فصل **بالتوازي** (بدل واحد ورا التاني) ومن غير قراءة
  /// إضافية لمستند كل فصل (نقاط الكروت بتيجي من [ClassModel]).
  /// [forceRefresh] بيتجاهل الكاش (للتحديث اليدوي).
  Future<Map<String, List<StudentModel>>> getStudentsForClasses(
    List<ClassModel> classes, {
    bool forceRefresh = false,
  }) async {
    final result = <String, List<StudentModel>>{};
    final now = DateTime.now();
    final toFetch = <ClassModel>[];
    for (final c in classes) {
      final cached = _studentsCache[c.id];
      if (!forceRefresh &&
          cached != null &&
          now.difference(cached.at) < _studentsCacheTtl) {
        result[c.id] = cached.students;
      } else {
        toFetch.add(c);
      }
    }
    await Future.wait(toFetch.map((c) async {
      final snapshot = await _firestore
          .collection('classes')
          .doc(c.id)
          .collection('students')
          .get();
      final students = snapshot.docs
          .map((doc) => StudentModel.fromMap(doc.data(), doc.id,
              classId: c.id, cardPoints: c.cardPoints))
          .toList();
      _studentsCache[c.id] = (at: DateTime.now(), students: students);
      result[c.id] = students;
    }));
    return result;
  }

  Future<List<StudentModel>> getStudents(String classId) async {
    final snapshot = await _firestore
        .collection('classes')
        .doc(classId)
        .collection('students')
        .get();
    final cardPoints = await getCardPoints(classId);

    return snapshot.docs
        .map((doc) => StudentModel.fromMap(doc.data(), doc.id,
            classId: classId, cardPoints: cardPoints))
        .toList();
  }

  /// تحميل المخدومين على صفحات (للأداء مع الفصول الكبيرة).
  /// [startAfterName] اسم آخر مخدوم في الصفحة السابقة (ترتيب بالاسم).
  Future<({List<StudentModel> students, bool hasMore})> getStudentsPage(
    String classId, {
    int limit = 40,
    String? startAfterName,
  }) async {
    final cardPoints = await getCardPoints(classId);
    Query<Map<String, dynamic>> q = _firestore
        .collection('classes')
        .doc(classId)
        .collection('students')
        .orderBy('name')
        .limit(limit + 1);

    if (startAfterName != null && startAfterName.isNotEmpty) {
      q = q.startAfter([startAfterName]);
    }

    final snapshot = await q.get();
    final docs = snapshot.docs;
    final hasMore = docs.length > limit;
    final page = hasMore ? docs.sublist(0, limit) : docs;
    final students = page
        .map((doc) => StudentModel.fromMap(doc.data(), doc.id,
            classId: classId, cardPoints: cardPoints))
        .toList();
    return (students: students, hasMore: hasMore);
  }

  /// إحصائيات مجمّعة خفيفة للفصل بدون تحميل كل سجلات الحضور بالتفصيل للـ UI.
  Future<Map<String, dynamic>> getClassAggregateStats(String classId) async {
    final students = await getStudents(classId);
    int totalPoints = 0;
    int totalWarnings = 0;
    int withAttendance = 0;
    final cardTotals = <String, int>{};

    for (final s in students) {
      totalPoints += s.points;
      totalWarnings += s.warningsCount;
      final counts = s.cardCounts();
      if (counts.values.any((n) => n > 0)) withAttendance++;
      counts.forEach((k, v) => cardTotals[k] = (cardTotals[k] ?? 0) + v);
    }

    // حفظ ملخص على مستند الفصل للاستخدام السريع لاحقاً
    try {
      await _firestore.collection('classes').doc(classId).set({
        'statsSummary': {
          'studentsCount': students.length,
          'totalPoints': totalPoints,
          'totalWarnings': totalWarnings,
          'withAttendance': withAttendance,
          'cardTotals': cardTotals,
          'updatedAt': DateTime.now().toIso8601String(),
        },
        'studentsCount': students.length,
      }, SetOptions(merge: true));
    } catch (_) {}

    return {
      'studentsCount': students.length,
      'totalPoints': totalPoints,
      'totalWarnings': totalWarnings,
      'withAttendance': withAttendance,
      'cardTotals': cardTotals,
    };
  }

  /// نقل مخدوم من فصل لفصل مع الاحتفاظ بنفس الحساب وسجل الحضور.
  Future<void> transferStudent({
    required StudentModel student,
    required String fromClassId,
    required String toClassId,
    String? actorName,
  }) async {
    invalidateStudentsCache();
    if (fromClassId == toClassId) {
      throw Exception('الفصل المصدر والوجهة واحد');
    }
    if (student.id.isEmpty) {
      throw Exception('معرّف المخدوم غير صالح');
    }

    final fromRef = _firestore
        .collection('classes')
        .doc(fromClassId)
        .collection('students')
        .doc(student.id);
    final toRef = _firestore
        .collection('classes')
        .doc(toClassId)
        .collection('students')
        .doc(student.id);

    final existing = await toRef.get();
    if (existing.exists) {
      throw Exception('المخدوم موجود بالفعل في الفصل الوجهة');
    }

    final source = await fromRef.get();
    if (!source.exists) {
      throw Exception('لم يتم العثور على المخدوم في الفصل المصدر');
    }

    final data = Map<String, dynamic>.from(source.data()!);
    data['classId'] = toClassId;

    final batch = _firestore.batch();
    batch.set(toRef, data);
    batch.delete(fromRef);
    batch.set(_firestore.collection('student_lookup').doc(student.id), {
      'classId': toClassId,
      'studentId': student.id,
    }, SetOptions(merge: true));
    batch.update(_firestore.collection('classes').doc(fromClassId), {
      'studentsCount': FieldValue.increment(-1),
    });
    batch.update(_firestore.collection('classes').doc(toClassId), {
      'studentsCount': FieldValue.increment(1),
    });
    await batch.commit();

    final fromLabel = await _classLabel(fromClassId);
    final toLabel = await _classLabel(toClassId);
    await _audit.log(
      action: AuditLogModel.actionTransferStudent,
      details:
          'نقل ${student.name} من فصل $fromLabel إلى فصل $toLabel مع الاحتفاظ بالحضور والحساب',
      actorName: actorName,
      classId: toClassId,
      studentId: student.id,
      studentName: student.name,
    );
  }

  /// حفظ أو مسح سبب تحذير معين (بيعدل الحقل ده بس من غير ما يلمس باقي البيانات).
  Future<void> setWarningReason(
    String classId,
    String studentId,
    String date,
    String option,
    String? reason,
  ) async {
    invalidateStudentsCache();
    SyncStatus.instance.track(studentId);
    await _firestore
        .collection('classes')
        .doc(classId)
        .collection('students')
        .doc(studentId)
        .update({
      FieldPath(['warningReasons', date, option]):
          (reason == null || reason.trim().isEmpty)
              ? FieldValue.delete()
              : reason.trim(),
    });
  }

  /// حذف تحذير واحد بس (تاريخ + كارت) من المخدوم، ومعاه سببه، وإعادة حساب النقاط.
  /// باقي التحذيرات والكروت بتفضل زي ما هي.
  Future<void> deleteWarning(
    String classId,
    String studentId,
    String date,
    String option, {
    String? studentName,
    String? actorName,
  }) async {
    invalidateStudentsCache();
    final ref = _firestore
        .collection('classes')
        .doc(classId)
        .collection('students')
        .doc(studentId);
    final snap = await ref.get();
    final data = snap.data();
    if (data == null) throw Exception('المخدوم غير موجود');

    final cardPoints = await getCardPoints(classId);
    final student = StudentModel.fromMap(data, snap.id,
        classId: classId, cardPoints: cardPoints);

    final newAttendance = <String, Map<String, bool>>{
      for (final e in student.attendance.entries)
        e.key: Map<String, bool>.from(e.value),
    };
    newAttendance[date]?.remove(option);
    final newPoints = StudentModel.pointsFromAttendance(
        newAttendance, cardPoints.isEmpty ? null : cardPoints);

    await ref.update({
      FieldPath(['attendance', date, option]): FieldValue.delete(),
      FieldPath(['warningReasons', date, option]): FieldValue.delete(),
      'points': newPoints,
    });

    // لو مفيش تحذيرات تانية في اليوم ده، نمسح خريطة الأسباب الفاضية.
    final remainingReasons = student.warningReasons[date];
    if (remainingReasons != null &&
        remainingReasons.keys.every((k) => k == option)) {
      try {
        await ref.update({
          FieldPath(['warningReasons', date]): FieldValue.delete(),
        });
      } catch (_) {}
    }

    await _audit.log(
      action: AuditLogModel.actionUpdateAttendance,
      details:
          'إلغاء تحذير «$option»${studentName != null ? " لـ $studentName" : ""} — يوم $date — النقاط: $newPoints',
      actorName: actorName,
      classId: classId,
      studentId: studentId,
      studentName: studentName,
    );
  }

  /// فهرس دخول المخدومين: student_lookup/{uid} = فصله.
  Future<void> _writeLookups(List<String> uids, String classId) async {
    for (var i = 0; i < uids.length; i += 400) {
      try {
        final batch = _firestore.batch();
        for (final uid in uids.skip(i).take(400)) {
          batch.set(_firestore.collection('student_lookup').doc(uid), {
            'classId': classId,
            'studentId': uid,
          }, SetOptions(merge: true));
        }
        await batch.commit();
      } catch (_) {
        // مش لازم يوقف الإضافة — المخدوم هيتسجل فهرسه أول ما يدخل
      }
    }
  }

  Future<String> _generateUniqueCode() async {
    String generateRandomCode() {
      Random random = Random();
      int code = 100000 + random.nextInt(900000);
      return code.toString();
    }

    String code;
    bool exists;
    var attempts = 0;
    do {
      code = generateRandomCode();
      attempts++;
      try {
        var query = await _firestore
            .collectionGroup('students')
            .where('code', isEqualTo: code)
            .get();
        exists = query.docs.isNotEmpty;
      } catch (_) {
        // القواعد الجديدة مابتسمحش للخادم يدوّر في كل الفصول.
        // مفيش مشكلة: لو الكود مستخدم، إنشاء الحساب هيفشل ونجرب كود تاني.
        exists = false;
      }
    } while (exists && attempts < 20);

    return code;
  }

  Future<void> addMultipleStudents(
      String classId, List<StudentModel> students) async {
    invalidateStudentsCache();
    try {
      // إنشاء Batch لإضافة جميع المخدومين دفعة واحدة
      WriteBatch batch = _firestore.batch();
      int addedCount = 0;
      final lookups = <String>[];

      for (var student in students) {
        try {
          // توليد كود فريد لكل مخدوم
          // إنشاء حساب لكل مخدوم (في جلسة منفصلة، فالخادم بيفضل مسجّل دخول).
          // لو الكود طلع مستخدم قبل كده، بنجرب كود تاني.
          String code = await _generateUniqueCode();
          String? createdId;
          for (var attempt = 0; attempt < 5 && createdId == null; attempt++) {
            try {
              createdId = await SecondaryAuth.createAccount(
                "$code@makhdom.com",
                '123456',
              );
            } on FirebaseAuthException catch (e) {
              if (e.code != 'email-already-in-use' || attempt == 4) rethrow;
              code = await _generateUniqueCode();
            }
          }
          String userId = createdId!;

          // تحديث بيانات الطالب
          StudentModel newStudent = student.copyWith(code: code, id: userId, classId: classId);

          // مرجع المخدوم في Firestore
          DocumentReference studentRef = _firestore
              .collection('classes')
              .doc(classId)
              .collection('students')
              .doc(userId);

          // إضافة المخدوم إلى Batch
          batch.set(studentRef, newStudent.toMap(), SetOptions(merge: true));
          lookups.add(userId);
          addedCount++;
        } catch (e) {
          print("⚠️ خطأ أثناء إضافة المخدوم ${student.name}: $e");
        }
      }

      // تنفيذ جميع العمليات دفعة واحدة
      await batch.commit();

      // فهرس دخول المخدوم (المخدوم بيلاقي فصله منه أول ما يسجل دخول)
      await _writeLookups(lookups, classId);

      // تحديث عدد المخدومين في الفصل
      await _firestore.collection('classes').doc(classId).update({
        'studentsCount': FieldValue.increment(addedCount),
      });

      print("✅ تم إضافة $addedCount مخدوم بنجاح!");
    } catch (e) {
      print("❌ خطأ أثناء إضافة المخدومين: $e");
      rethrow;
    }
  }

  // Future<void> addStudent(String classId, StudentModel student) async {
  //   try {
  //     // التحقق من بيانات الخادم
  //     String? savedEmail = await storage.read(key: 'email');
  //     String? savedPassword = await storage.read(key: 'password');

  //     if (savedEmail == null || savedPassword == null) {
  //       throw Exception('لا يمكن استرجاع بيانات الخادم');
  //     }

  //     // توليد كود فريد للمخدوم
  //     String code = await _generateUniqueCode();

  //     // إنشاء حساب المخدوم
  //     final userCredential = await _auth.createUserWithEmailAndPassword(
  //       email: "$code@makhdom.com",
  //       password: '123456',
  //     );

  //     String userId = userCredential.user!.uid;

  //     // تحديث بيانات الطالب
  //     student = student.copyWith(
  //       code: code,
  //     );

  //     // حفظ بيانات المخدوم داخل الفصل في Firestore
  //     await _firestore
  //         .collection('classes')
  //         .doc(classId)
  //         .collection('students')
  //         .doc(userId)
  //         .set(student.toMap(), SetOptions(merge: true));

  //     // تحديث عدد المخدومين في الفصل
  //     await _firestore.collection('classes').doc(classId).update({
  //       'studentsCount': FieldValue.increment(1),
  //     });

  //     // إعادة تسجيل الخادم
  //     await _auth.signInWithEmailAndPassword(
  //         email: savedEmail, password: savedPassword);
  //   } catch (e) {
  //     print("❌ خطأ أثناء إضافة المخدوم: $e");
  //     rethrow; // إعادة رمي الخطأ للتعامل معه في مكان النداء
  //   }
  // }

// دالة توليد كلمة مرور عشوائية

  //✅ إضافة مخدوم جديد مع التأكد من عدم تكرار الكود
  // Future<void> addStudent(String classId, StudentModel student) async {
  //   try {
  //     final currentUser = FirebaseAuth.instance.currentUser;
  //     if (currentUser == null) {
  //       print("❌ لا يوجد مستخدم مسجل حاليًا");
  //       return;
  //     }
  //     String code = await _generateUniqueCode();

  //     // إنشاء حساب بالمخدوم في Firebase Authentication
  //     final userCredential = await _auth.createUserWithEmailAndPassword(
  //       email: "$code@makhdom.com",
  //       password: '123456', // يفضل توليد كلمة مرور عشوائية لاحقًا
  //     );

  //     String userId = userCredential.user!.uid;

  //     // تحديث بيانات الطالب مع إضافة الكود والمعرف الخاص به
  //     student = student.copyWith(code: code);

  // // حفظ بيانات المخدوم داخل الفصل في Firestore
  // await _firestore
  //     .collection('classes')
  //     .doc(classId)
  //     .collection('students')
  //     .doc(userId)
  //     .set(student.toMap(), SetOptions(merge: true));

  // // تحديث عدد المخدومين في الفصل
  // await _firestore.collection('classes').doc(classId).update({
  //   'studentsCount': FieldValue.increment(1),
  // });

  //     print("تم إضافة المخدوم بنجاح!");
  //   } catch (e) {
  //     print("خطأ أثناء إضافة المخدوم: $e");
  //   }
  // }

  Future<void> deleteStudent(String classId, String studentId,
      {String? studentName}) async {
    invalidateStudentsCache();
    await _firestore
        .collection('classes')
        .doc(classId)
        .collection('students')
        .doc(studentId)
        .delete();

    await _firestore.collection('classes').doc(classId).update({
      'studentsCount': FieldValue.increment(-1),
    });
    await _audit.log(
      action: AuditLogModel.actionDeleteStudent,
      details: 'حذف المخدوم${studentName != null ? " $studentName" : ""}',
      classId: classId,
      studentId: studentId,
      studentName: studentName,
    );
  }

  /// حذف المخدوم نهائيًا: مستنده في Firestore + حسابه في Firebase Authentication.
  ///
  /// حذف حساب Auth لمستخدم تاني مش متاح من التطبيق مباشرة، فبنسجل دخول
  /// مؤقتًا بحساب المخدوم (الكود + كلمة المرور الافتراضية) ونحذفه،
  /// وبعدين نرجع نسجل دخول الخادم بالبيانات المحفوظة (نفس طريقة إضافة المخدومين).
  /// بترجع true لو حساب Auth اتحذف، و false لو اتحذف المستند بس.
  Future<bool> deleteStudentCompletely(
      String classId, StudentModel student) async {
    invalidateStudentsCache();
    await _firestore
        .collection('classes')
        .doc(classId)
        .collection('students')
        .doc(student.id)
        .delete();
    try {
      await _firestore.collection('classes').doc(classId).update({
        'studentsCount': FieldValue.increment(-1),
      });
    } catch (_) {}
    // تسجيل العملية في سجل العمليات
    await _audit.log(
      action: AuditLogModel.actionDeleteStudent,
      details: 'حذف المخدوم ${student.name} نهائيًا',
      classId: classId,
      studentId: student.id,
      studentName: student.name,
    );

    if (student.code.isEmpty) return false;
    return deleteMakhdomAuthAccount(student.code);
  }

  /// حذف حساب Auth لمخدوم فقط (المستند يفترض اتحذف قبل كده).
  /// بترجع true لو الحساب اتحذف.
  Future<bool> deleteMakhdomAuthAccount(String code) async {
    if (code.isEmpty) return false;
    // في جلسة منفصلة، فجلسة الخادم/الأدمن مابتتغيرش
    // (ومابقيناش محتاجين كلمة مرور الخادم محفوظة على الجهاز).
    try {
      await SecondaryAuth.deleteAccount('$code@makhdom.com', '123456');
      return true;
    } catch (e) {
      print('تعذر حذف حساب المخدوم من Authentication ($code): $e');
      return false;
    }
  }

  /// حذف فصل بالكامل: كل المخدومين (Firestore + Auth) ثم مستند الفصل.
  Future<Map<String, int>> deleteClassWithStudents(String classId) async {
    invalidateStudentsCache();
    final classSnapshot = await _firestore.collection('classes').doc(classId).get();
    final classData = classSnapshot.data() ?? <String, dynamic>{};
    final snapshot = await _firestore
        .collection('classes')
        .doc(classId)
        .collection('students')
        .get();

    int firestoreDeleted = 0;
    int authDeleted = 0;
    int authFailed = 0;

    final docs = snapshot.docs;
    // حذف مستندات Firestore على batches
    for (var i = 0; i < docs.length; i += 400) {
      final end = (i + 400) > docs.length ? docs.length : i + 400;
      final chunk = docs.sublist(i, end);
      final batch = _firestore.batch();
      for (final doc in chunk) {
        batch.delete(doc.reference);
        firestoreDeleted++;
      }
      await batch.commit();
    }

    // حذف حسابات Auth
    for (final doc in docs) {
      final code = (doc.data()['code'] ?? '').toString();
      if (code.isEmpty) {
        authFailed++;
        continue;
      }
      final ok = await deleteMakhdomAuthAccount(code);
      if (ok) {
        authDeleted++;
      } else {
        authFailed++;
      }
    }

    // حذف مستند الفصل
    await _firestore.collection('classes').doc(classId).delete();
    // صلاحيات الخدام على الفصل وكوده
    await AccessRepository(firestore: _firestore).removeClassAccess(
      classId,
      adminCode: classData['adminCode']?.toString().trim() ?? '',
      classCode: classData['classCode']?.toString() ?? '',
    );

    await _audit.log(
      action: AuditLogModel.actionDeleteClass,
      details:
          'حذف فصل $classId مع $firestoreDeleted مخدوم (Auth نجح: $authDeleted / فشل: $authFailed)',
      classId: classId,
      className: classData['className']?.toString(),
      adminCode: classData['adminCode']?.toString(),
      churchName: classData['churchName']?.toString(),
    );

    return {
      'firestoreDeleted': firestoreDeleted,
      'authDeleted': authDeleted,
      'authFailed': authFailed,
    };
  }

  Future<void> resetStudentPoints(String classId, String studentId, {
    String? studentName,
    String? actorName,
  }) async {
    invalidateStudentsCache();
    await _firestore
        .collection('classes')
        .doc(classId)
        .collection('students')
        .doc(studentId)
        .update({
      'attendance': {},
      'points': 0,
      'warningReasons': FieldValue.delete(),
    });
    await _audit.log(
      action: AuditLogModel.actionResetPoints,
      details: 'تصفير نقاط وكروت${studentName != null ? " لـ $studentName" : ""}',
      actorName: actorName,
      classId: classId,
      studentId: studentId,
      studentName: studentName,
    );
  }

  /// تصفير نقاط وكروت كل مخدومين الفصل (بيمسح الحضور المسجل والنقاط وأسباب التحذير).
  Future<int> resetClassPoints(String classId) async {
    invalidateStudentsCache();
    final snapshot = await _firestore
        .collection('classes')
        .doc(classId)
        .collection('students')
        .get();
    final docs = snapshot.docs;
    for (var i = 0; i < docs.length; i += 400) {
      final batch = _firestore.batch();
      for (final doc in docs.skip(i).take(400)) {
        batch.update(doc.reference, {
          'attendance': {},
          'points': 0,
          'warningReasons': FieldValue.delete(),
        });
      }
      await batch.commit();
    }
    final classLabel = await _classLabel(classId);
    await _audit.log(
      action: AuditLogModel.actionResetClassPoints,
      details: 'تصفير نقاط كل مخدومين فصل $classLabel — العدد: ${docs.length}',
      classId: classId,
    );
    return docs.length;
  }

  Future<void> updateAttendance(
    String classId,
    String studentId,
    Map<String, Map<String, bool>> attendance,
    int points, {
    String? studentName,
    String? actorName,
    String? cardName,
    String? date,
    bool? checked,
  }) async {
    invalidateStudentsCache();
    // علامة "لسه مارفعش" لحد ما الكتابة توصل للسيرفر
    SyncStatus.instance.track(studentId);
    final attendanceWrite = _firestore
        .collection('classes')
        .doc(classId)
        .collection('students')
        .doc(studentId)
        .update({
      'attendance': attendance,
      'points': points,
    });
    // إشعار للمخدوم: "الخادم فلان سجّلك كروت ... يوم كذا" (إشعار واحد لكل يوم).
    // بيتبعت بعد ثواني من آخر تعديل، علشان لو الخادم علّم كذا كارت ورا بعض
    // يوصل إشعار واحد فيه كل الكروت بدل إشعار مع كل ضغطة.
    if (date != null && date.isNotEmpty) {
      _scheduleCardsNotification(classId, studentId, date, attendance, points);
    }
    // Start audit write immediately too: both writes are locally queued by
    // Firestore while offline, instead of waiting for attendance ACK first.
    unawaited(_audit.log(
      action: AuditLogModel.actionUpdateAttendance,
      details: cardName == null
          ? 'تحديث حضور/كروت${studentName != null ? " لـ $studentName" : ""} — النقاط: $points'
          : '${checked == false ? 'إلغاء' : 'إضافة'} كارت «$cardName»${studentName != null ? " لـ $studentName" : ""}'
              '${date != null ? " — يوم $date" : ""} — النقاط: $points',
      actorName: actorName,
      classId: classId,
      studentId: studentId,
      studentName: studentName,
    ));
    await attendanceWrite;
  }

  static const List<String> _dayNames = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  /// "الجمعة 27/11"
  static String _prettyDayDate(String date) {
    final parsed = DateTime.tryParse(date);
    if (parsed == null) return date;
    return '${_dayNames[parsed.weekday - 1]} ${parsed.day}/${parsed.month}';
  }

  /// نص إشعار الكروت: الكروت اللي اتسجلت + التحذيرات + مجموع النقاط.
  static String _cardsSummary(Map<String, bool>? options, int points) {
    final cards = <String>[];
    final warnings = <String>[];
    options?.forEach((option, checked) {
      if (!checked) return;
      if (StudentModel.isWarningOption(option)) {
        warnings.add(option);
      } else {
        cards.add(option);
      }
    });
    final lines = <String>[
      if (cards.isNotEmpty) '✅ الكروت: ${cards.join('، ')}',
      if (warnings.isNotEmpty) '⚠️ ${warnings.join('، ')}',
      '⭐ مجموع نقاطك دلوقتي: $points نقطة',
    ];
    return lines.join('\n');
  }

  static final Map<String, Timer> _cardTimers = {};

  void _scheduleCardsNotification(String classId, String studentId,
      String date, Map<String, Map<String, bool>> attendance, int points) {
    final key = '${studentId}_$date';
    _cardTimers[key]?.cancel();
    _cardTimers[key] = Timer(const Duration(seconds: 12), () async {
      _cardTimers.remove(key);
      final options = attendance[date];
      final hasCards = options?.values.any((v) => v) ?? false;
      if (!hasCards) return; // اتلغى كل حاجة: مفيش إشعار
      final servant = await CurrentServant.name();
      await NotificationRepository().send(
        audience: NotificationAudience.student(studentId),
        type: 'cards_recorded',
        title: '$servant سجّلك كروت يوم ${_prettyDayDate(date)} ✨',
        body: _cardsSummary(options, points),
        id: 'cards_${studentId}_$date',
        classId: classId,
        studentId: studentId,
      );
    });
  }


  Future<void> updateStudent(String classId, StudentModel student, {
    String? actorName,
  }) async {
    invalidateStudentsCache();
    await _firestore
        .collection('classes')
        .doc(classId)
        .collection('students')
        .doc(student.id)
        .update(student.toMap());
    await _audit.log(
      action: AuditLogModel.actionUpdateStudent,
      details: 'تعديل بيانات المخدوم ${student.name}',
      actorName: actorName,
      classId: classId,
      studentId: student.id,
      studentName: student.name,
    );
  }

  // ───────────────────────── نشاط المخدومين (للأدمن) ─────────────────────────

  /// هل الأدمن أوقف المخدوم ده؟ لو القراءة فشلت (قواعد/شبكة) بنسمح بالدخول.
  Future<bool> isMakhdomBlocked(String uid) async {
    try {
      final doc =
          await _firestore.collection('makhdom_activity').doc(uid).get();
      return doc.data()?['blocked'] == true;
    } catch (_) {
      return false;
    }
  }

  /// تسجيل دخول المخدوم: آخر دخول + عدد مرات الدخول + بيانات فصله واجتماعه وكنيسته.
  Future<void> recordMakhdomLogin(StudentModel student,
      {bool countAsLogin = true}) async {
    try {
      Map<String, dynamic> classData = {};
      try {
        final classDoc =
            await _firestore.collection('classes').doc(student.classId).get();
        classData = classDoc.data() ?? {};
      } catch (_) {}
      final now = DateTime.now().toIso8601String();
      final ref = _firestore.collection('makhdom_activity').doc(student.id);
      final existing = await ref.get();
      await ref.set({
        'code': student.code,
        'name': student.name,
        'classId': student.classId,
        'classYear': classData['classYear']?.toString().trim() ?? '',
        'classGender': classData['classGender']?.toString().trim() ?? '',
        'meetingName': classData['className']?.toString().trim() ?? '',
        'churchName': classData['churchName']?.toString().trim() ?? '',
        'adminCode': classData['adminCode']?.toString().trim() ?? '',
        'lastLoginAt': now,
        if (!existing.exists || existing.data()?['firstLoginAt'] == null)
          'firstLoginAt': now,
        if (countAsLogin) 'loginCount': FieldValue.increment(1),
      }, SetOptions(merge: true));
    } catch (e) {
      // تسجيل النشاط مش لازم يمنع المخدوم من الدخول.
      print('تعذر تسجيل نشاط المخدوم: $e');
    }
  }

  Future<List<MakhdomActivity>> fetchMakhdomActivity() async {
    final snap = await _firestore.collection('makhdom_activity').get();
    return snap.docs
        .map((d) => MakhdomActivity.fromMap(d.id, d.data()))
        .toList();
  }

  Future<void> setMakhdomBlocked(String uid, bool blocked) async {
    await _firestore
        .collection('makhdom_activity')
        .doc(uid)
        .set({'blocked': blocked}, SetOptions(merge: true));
  }

  Future<void> deleteMakhdomActivity(String uid) async {
    await _firestore.collection('makhdom_activity').doc(uid).delete();
  }

  /// مسح عدة تسجيلات نشاط مرة واحدة (التسجيل بس، مش حساب المخدوم ولا بياناته).
  Future<void> deleteMakhdomActivities(Iterable<String> uids) async {
    final ids = uids.toList();
    for (var i = 0; i < ids.length; i += 400) {
      final batch = _firestore.batch();
      for (final id in ids.skip(i).take(400)) {
        batch.delete(_firestore.collection('makhdom_activity').doc(id));
      }
      await batch.commit();
    }
  }

  Future<String?> loginMokhdoum(String code, String password) async {
    final FirebaseAuth auth = FirebaseAuth.instance;

    String email = "$code@makhdom.com"; // إنشاء البريد بناءً على الكود

    try {
      UserCredential userCredential = await auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      return userCredential.user?.uid;
    } catch (e) {
      print("خطأ أثناء تسجيل الدخول: $e");
    }
    return null;
  }

  Future<StudentModel?> getMakhdomData(String userId) async {
    // المسار السريع: قراءة فصل المخدوم من فهرس صغير (قراءة واحدة).
    // لو قواعد Firestore لم تسمح بالفهرس، نستخدم التوافق الرجعي بدون تعطيل الدخول.
    DocumentSnapshot<Map<String, dynamic>>? lookup;
    String? indexedClassId;
    try {
      lookup = await _firestore.collection('student_lookup').doc(userId).get();
      indexedClassId = lookup.data()?['classId'] as String?;
    } catch (_) {
      // سيُعاد بناء الفهرس بعد العثور على المخدوم إذا كانت القواعد تسمح.
    }

    if (indexedClassId != null && indexedClassId.isNotEmpty) {
      final studentDoc = await _firestore
          .collection('classes')
          .doc(indexedClassId)
          .collection('students')
          .doc(userId)
          .get();
      if (studentDoc.exists && studentDoc.data() != null) {
        return StudentModel.fromMap(
          studentDoc.data()!,
          studentDoc.id,
          classId: indexedClassId,
          cardPoints: await getCardPoints(indexedClassId),
        );
      }
    }

    // توافق رجعي: أول دخول للمخدومين الحاليين أو عند غياب صلاحية الفهرس.
    // بعد العثور عليه نحفظ classId، وبالتالي الدخول القادم سيكون مباشرًا.
    final classesSnapshot = await _firestore.collection('classes').get();
    for (final classDoc in classesSnapshot.docs) {
      final studentDoc = await classDoc.reference
          .collection('students')
          .doc(userId)
          .get();
      if (studentDoc.exists && studentDoc.data() != null) {
        try {
          await _firestore.collection('student_lookup').doc(userId).set({
            'classId': classDoc.id,
            'studentId': userId,
          }, SetOptions(merge: true));
        } catch (_) {
          // عدم توفر صلاحية الفهرس لا يمنع تسجيل دخول المخدوم.
        }
        return StudentModel.fromMap(
          studentDoc.data()!,
          studentDoc.id,
          classId: classDoc.id,
          cardPoints:
              ClassModel.parseCardPoints(classDoc.data()['cardPoints']),
        );
      }
    }
    return null;
  }




}
