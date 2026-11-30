import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/access_watcher.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:async';
import 'package:absence_management/core/birthdays.dart';
import 'package:absence_management/core/honor_board.dart';
import 'package:absence_management/presentation/screens/page3/birthdays_page.dart';
import 'package:absence_management/presentation/screens/page3/lessons_page.dart';
import 'package:absence_management/core/sync_status.dart';
import 'package:absence_management/core/appearance.dart';
import 'dart:convert';
import 'package:absence_management/business_logic/Class_cubit/class_cubit.dart';
import 'package:absence_management/business_logic/student_cubit/student_cubit.dart';
import 'package:absence_management/core/absence_reminders.dart';
import 'package:absence_management/core/saved_access.dart';
import 'package:absence_management/data/repo/notification_repository.dart';
import 'package:absence_management/presentation/reusable_widget/notification_bell.dart';
import 'package:absence_management/presentation/screens/page0/splash_page.dart';
import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:absence_management/data/services/class_export_service.dart';
import 'package:absence_management/data/services/class_import_service.dart';
import 'package:absence_management/presentation/screens/page3/class_statistics_page.dart';
import 'package:absence_management/presentation/screens/page3/follow_up_page.dart';
import 'package:absence_management/presentation/screens/page4/add_student.dart';
import 'package:absence_management/presentation/screens/page4/competition_page.dart';
import 'package:absence_management/presentation/screens/page4/student_details_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:shared_preferences/shared_preferences.dart';

class ClassPage extends StatefulWidget {
  final String classId;

  const ClassPage({super.key, required this.classId});

  @override
  State<ClassPage> createState() => _ClassPageState();
}

class _ClassPageState extends State<ClassPage> {
  Map<String, List<String>> meetingDates = {};
  List<String> months = [
    'يناير',
    'فبراير',
    'مارس',
    'ابريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر'
  ];

  List<dynamic>? attendanceOptions = [];
  String? day;
  ClassModel? _classInfo;
  Map<String, int> _cardPoints = {};
  bool _ready = false;
  bool _importing = false;
  int _initialMonthIndex = DateTime.now().month - 1;
  int _initialDateIndex = 0;
  final TextEditingController _attendanceSearchController = TextEditingController();
  String _attendanceSearch = '';
  String _attendanceFilter = 'الكل';

  StreamSubscription<StudentState>? _studentSub;
  List<StudentModel>? _latestStudents;
  Timer? _honorTimer;
  bool _birthdaysChecked = false;

  @override
  void initState() {
    super.initState();
    // لو صلاحيته على الفصل اتشالت (أو الفصل اتمسح) وهو جواه: يطلع برسالة
    AccessWatcher.forClass(widget.classId, () => _onAccessLost(
          'صلاحيتك على الفصل ده اتشالت أو الفصل اتمسح.\nلو فيه لبس كلّم أمين الاجتماع.',
        )).then((w) {
      if (mounted) {
        _accessWatcher = w;
      } else {
        w?.dispose();
      }
    });
    final cubit = context.read<StudentCubit>();
    _studentSub = cubit.stream.listen((state) {
      if (state is StudentLoaded) {
        _latestStudents = state.students;
        _runClassTasks();
      }
    });
    // بعد أي تسجيل حضور: نحدّث لوحة الشرف بعد شوية (مش مع كل ضغطة)
    SyncStatus.instance.addListener(_scheduleHonorUpdate);
    cubit.getStudents(widget.classId);
    _init();
  }

  Future<void> _init() async {
    await _clearSavedDates();
    try {
      await _loadMeetingDay();
    } catch (_) {
      // لو حصل خطأ في التحميل نعرض الصفحة بالبيانات المتاحة
    }
    if (mounted) setState(() => _ready = true);
    _runClassTasks();
  }

  /// مهام في الخلفية أول ما بيانات الفصل والمخدومين يجهزوا:
  /// إشعار أعياد ميلاد الشهر (آخر يوم اجتماع في الشهر) + تحديث لوحة الشرف.
  void _runClassTasks() {
    final students = _latestStudents;
    final info = _classInfo;
    if (students == null || !_ready) return;
    if (!_birthdaysChecked && info != null) {
      _birthdaysChecked = true;
      unawaited(Birthdays.maybeNotifyServants(
        classId: widget.classId,
        meetingDay: info.meetingDay,
        students: students,
        className: info.shortName,
      ));
    }
    unawaited(HonorService.publish(widget.classId, students, _cardPoints));
  }

  void _scheduleHonorUpdate() {
    if (!SyncStatus.instance.hasPending) return;
    _honorTimer?.cancel();
    _honorTimer = Timer(const Duration(seconds: 20), () {
      final students = _latestStudents;
      if (students != null) {
        unawaited(HonorService.publish(widget.classId, students, _cardPoints));
      }
    });
  }

  /// اسم الفصل اللي بيظهر فوق (مثال: "تانية اولاد").
  String get _classTitle {
    final name = _classInfo?.shortName ?? '';
    return name.isEmpty ? widget.classId : name;
  }

  /// أقرب يوم اجتماع للتاريخ الحالي (علشان الصفحة تفتح عليه علطول).
  void _selectNearestMeeting() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    int? bestDiff;
    for (var m = 0; m < months.length; m++) {
      final dates = meetingDates[months[m]] ?? [];
      for (var i = 0; i < dates.length; i++) {
        final parsed = DateTime.tryParse(dates[i]);
        if (parsed == null) continue;
        final diff = parsed.difference(today).inDays.abs();
        if (bestDiff == null || diff < bestDiff) {
          bestDiff = diff;
          _initialMonthIndex = m;
          _initialDateIndex = i;
        }
      }
    }
  }

  Future<void> _loadMeetingDay() async {
    final classInfo = await ClassRepository().getClassById(widget.classId);
    _classInfo = classInfo;
    if (classInfo != null) {
      attendanceOptions = classInfo.attendanceOptions;
      day = classInfo.meetingDay;
      _cardPoints = classInfo.cardPoints;
    } else {
      if (!mounted) return;
      attendanceOptions =
          await context.read<ClassCubit>().getOptions(widget.classId);
      if (!mounted) return;
      day = await context.read<ClassCubit>().getMeetingDay(widget.classId);
    }

    SharedPreferences prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey('meetingDates')) {
      Map<String, dynamic> savedDates = Map<String, dynamic>.from(
          jsonDecode(prefs.getString('meetingDates')!));
      meetingDates = savedDates
          .map((key, value) => MapEntry(key, List<String>.from(value)));
    } else if (day != null) {
      _generateMeetingDates(day!);
      await _saveMeetingDates();
    }
    _selectNearestMeeting();
    if (mounted) setState(() {});
  }

  Future<void> _saveMeetingDates() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('meetingDates', jsonEncode(meetingDates));
  }

  Future<void> _clearSavedDates() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove('meetingDates');
  }

  void _generateMeetingDates(String selectedDay) {
    if (meetingDates.isNotEmpty) return;

    Map<String, int> daysMap = {
      'الاثنين': 1,
      'الثلاثاء': 2,
      'الأربعاء': 3,
      'الخميس': 4,
      'الجمعة': 5,
      'السبت': 6,
      'الأحد': 7,
    };

    int targetDay = daysMap[selectedDay] ?? 5;
    int currentYear = DateTime.now().year;

    for (int month = 1; month <= 12; month++) {
      DateTime firstDayOfMonth = DateTime(currentYear, month, 1);
      DateTime firstMeetingDay = firstDayOfMonth;

      while (firstMeetingDay.weekday != targetDay) {
        firstMeetingDay = firstMeetingDay.add(const Duration(days: 1));
      }

      List<String> dates = [];
      DateTime currentMeetingDay = firstMeetingDay;

      while (currentMeetingDay.month == month) {
        dates.add(
            "${currentMeetingDay.year}-${currentMeetingDay.month.toString().padLeft(2, '0')}-${currentMeetingDay.day.toString().padLeft(2, '0')}");
        currentMeetingDay = currentMeetingDay.add(const Duration(days: 7));
      }

      meetingDates[months[month - 1]] = dates;
    }
    _saveMeetingDates();
  }

  bool _checkBirthdayAuto(StudentModel student, String date, String option) {
    if (option == 'عيد الميلاد' || option == 'عيد ميلاد') {
      DateTime meetingDay = DateTime.parse(date);
      bool isBirthday = context
          .read<StudentCubit>()
          .isBirthdayNearMeeting(student.birthDate, meetingDay);

      if (isBirthday && !(student.attendance[date]?[option] ?? false)) {
        student.attendance[date]?[option] = true;
        student.points = student.computePoints(_cardPoints);
        context.read<StudentCubit>().updateAttendance(widget.classId, student,
            cardName: option, date: date, checked: true);
      }
      return isBirthday;
    }
    return false;
  }

  bool _hasWarnings(StudentModel student) {
    return _calculateWarnings(student) > 0;
  }

  int _calculateWarnings(StudentModel student) {
    int warningsCount = 0;
    for (final dateEntry in student.attendance.entries) {
      for (final option in dateEntry.value.entries) {
        if (option.value && StudentModel.isWarningOption(option.key)) {
          warningsCount++;
        }
      }
    }
    return warningsCount;
  }

  Future<void> _exportClassData() async {
    final studentState = context.read<StudentCubit>().state;
    if (studentState is! StudentLoaded) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('بيانات المخدومين لم تكتمل بعد، حاول مرة أخرى.')),
      );
      return;
    }
    try {
      final classInfo = await ClassRepository().getClassById(widget.classId);
      if (classInfo == null) throw Exception('لم يتم العثور على بيانات الفصل');
      await ClassExportService().exportClassStudents(
        classInfo: classInfo,
        students: studentState.students,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تصدير بيانات الفصل: $e')),
      );
    }
  }

  /// استيراد مخدومين من ملف Excel/CSV وإضافتهم للفصل
  /// (بنفس طريقة "إضافة مخدوم" العادية، ومن غير ما يمس المخدومين الموجودين).
  Future<void> _importClassData() async {
    if (_importing) return;
    final studentCubit = context.read<StudentCubit>();
    final messenger = ScaffoldMessenger.of(context);
    ClassImportResult? result;
    try {
      result = await ClassImportService().pickAndParse();
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text('تعذر قراءة الملف: ${e.toString().replaceFirst('Exception: ', '')}')));
      return;
    }
    if (result == null || !mounted) return;

    final existingNames = <String>{};
    final state = studentCubit.state;
    if (state is StudentLoaded) {
      existingNames.addAll(state.students.map((s) => s.name.trim()));
    }
    final seen = <String>{};
    final newRows = result.rows.where((row) {
      final name = row.name.trim();
      if (existingNames.contains(name) || seen.contains(name)) return false;
      seen.add(name);
      return true;
    }).toList();
    final skipped = result.rows.length - newRows.length;

    if (newRows.isEmpty) {
      messenger.showSnackBar(SnackBar(
          content: Text(result.rows.isEmpty
              ? 'الملف لا يحتوي على أسماء مخدومين'
              : 'كل المخدومين في الملف مسجلين بالفعل في الفصل')));
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(Icons.upload_file_rounded, color: AppColors.fg(Color(0xFF7552C8))),
        title: const Text('استيراد المخدومين'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('الملف: ${result!.fileName}',
                  style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 12)),
              const SizedBox(height: 8),
              Text('سيتم إضافة ${newRows.length} مخدوم جديد إلى الفصل.',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              if (skipped > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('تم تجاهل $skipped اسم مكرر أو مسجل بالفعل.',
                      style: TextStyle(color: AppColors.fg(Colors.deepOrange), fontSize: 12)),
                ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: ListView(
                  shrinkWrap: true,
                  children: newRows
                      .map((row) => ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.person_outline_rounded, size: 20),
                            title: Text(row.name),
                            subtitle: row.phone.isEmpty ? null : Text(row.phone),
                          ))
                      .toList(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('استيراد'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _importing = true);
    messenger.showSnackBar(SnackBar(
        content: Text('جارٍ إضافة ${newRows.length} مخدوم... من فضلك انتظر'),
        duration: const Duration(seconds: 30)));
    try {
      await studentCubit.addStudents(
          widget.classId, ClassImportService.toStudents(widget.classId, newRows));
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('تم استيراد ${newRows.length} مخدوم بنجاح')));
    } catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('تعذر استيراد المخدومين: $e')));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  /// نافذة كتابة سبب التحذير. بترجع null لو المستخدم لغى.
  Future<String?> _askWarningReason(StudentModel student, String option,
      {String initial = ''}) {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(Icons.warning_amber_rounded, color: AppColors.fg(Color(0xFFD32F2F))),
        title: Text('$option - ${student.name}', textAlign: TextAlign.center),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          minLines: 2,
          textInputAction: TextInputAction.newline,
          decoration: const InputDecoration(
            labelText: 'سبب التحذير',
            hintText: 'اكتب سبب التحذير هنا',
            alignLabelWithHint: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.bg(const Color(0xFFD32F2F))),
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  void _saveWarningReason(
      StudentModel student, String date, String option, String? reason) {
    final reasons = <String, Map<String, String>>{
      for (final entry in student.warningReasons.entries)
        entry.key: Map<String, String>.from(entry.value),
    };
    final dayReasons = reasons.putIfAbsent(date, () => <String, String>{});
    if (reason == null || reason.isEmpty) {
      dayReasons.remove(option);
      if (dayReasons.isEmpty) reasons.remove(date);
    } else {
      dayReasons[option] = reason;
    }
    student.warningReasons = reasons;
    StudentRepository()
        .setWarningReason(widget.classId, student.id, date, option, reason)
        .catchError((_) {});
  }

  Future<void> _confirmExit() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(Icons.logout_rounded, color: AppColors.fg(Color(0xFF7552C8))),
        title: const Text('الخروج من الفصل'),
        content: const Text(
            'هترجع للصفحة الرئيسية، ولما تحب تدخل الفصل تاني هتكتب كود الفصل.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('خروج'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _changeClass();
  }

  /// المخدوم "حاضر" لو اتسجل له أي كارت غير التحذير وعيد الميلاد.
  static bool _isPresent(StudentModel student, String date) {
    final options = student.attendance[date];
    if (options == null) return false;
    return options.entries.any((e) =>
        e.value &&
        !StudentModel.isWarningOption(e.key) &&
        !StudentModel.isBirthdayOption(e.key));
  }

  void _openPage(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  AccessWatcher? _accessWatcher;

  Future<void> _onAccessLost(String message) async {
    if (!mounted) return;
    await SavedAccess.clear();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.lock_outline_rounded),
        title: const Text('مابقاش ليك صلاحية'),
        content: Text(message),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام'))],
      ),
    );
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SplashPage(autoOpen: false)),
      (route) => false,
    );
  }

  // تغيير الفصل: بيمسح الكود المحفوظ ويرجع للشاشة الرئيسية
  Future<void> _changeClass() async {
    await SavedAccess.clear();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SplashPage(autoOpen: false)),
      (route) => false,
    );
  }


  @override
  void dispose() {
    _accessWatcher?.dispose();
    _studentSub?.cancel();
    SyncStatus.instance.removeListener(_scheduleHonorUpdate);
    _honorTimer?.cancel();
    final students = _latestStudents;
    if (students != null) {
      unawaited(HonorService.publish(widget.classId, students, _cardPoints));
    }
    _attendanceSearchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: AppColors.bg(const Color(0xFF7552C8)),
          centerTitle: true,
          title: const Text('تسجيل الكروت'),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return DefaultTabController(
      length: months.length,
      initialIndex: _initialMonthIndex,
      child: Scaffold(
        backgroundColor: AppColors.bg(Theme.of(context).scaffoldBackgroundColor),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: AppColors.bg(const Color(0xFF7552C8)),
          centerTitle: true,
          leading: const AppearanceButton(),
          actions: [
            // جرس الإشعارات: مسابقات بدأها المخدومين + تذكيرات افتقاد الغايبين
            BlocBuilder<StudentCubit, StudentState>(
              builder: (context, state) => NotificationBell(
                audiences: [
                  NotificationAudience.classServants(widget.classId),
                  // إشعارات خاصة بالخادم ده (مثلًا مخدوم خلّص مسابقة هو اللي عاملها)
                  if (FirebaseAuth.instance.currentUser != null)
                    NotificationAudience.servant(FirebaseAuth.instance.currentUser!.uid),
                ],
                extra: state is StudentLoaded
                    ? AbsenceReminders.compute(state.students, widget.classId)
                    : const [],
                color: Colors.white,
              ),
            ),
            Padding(
              padding: EdgeInsetsDirectional.only(end: 6.w),
              child: TextButton.icon(
                onPressed: _confirmExit,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.fg(Colors.white),
                  backgroundColor: AppColors.bg(Colors.white.withOpacity(.14)),
                  padding: EdgeInsets.symmetric(horizontal: 10.w),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                ),
                icon: const Icon(Icons.logout_rounded, size: 19),
                label: Text('خروج', style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
          title: Text(
            _classTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 18.sp,
                color: AppColors.fg(Colors.white),
                fontWeight: FontWeight.bold),
          ),
          bottom: TabBar(
            indicatorSize: TabBarIndicatorSize.label,
            labelPadding: EdgeInsets.symmetric(horizontal: 12.w),
            labelColor: AppColors.fg(Colors.white),
            tabAlignment: TabAlignment.start,
            unselectedLabelColor: AppColors.fg(Colors.white),
            labelStyle: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold),
            unselectedLabelStyle: TextStyle(fontSize: 15.sp),
            isScrollable: true,
            tabs: months.map((month) => Tab(text: month)).toList(),
          ),
        ),
        body: TabBarView(
          physics: const BouncingScrollPhysics(),
          children: months.map((month) {
            final dates = meetingDates[month] ?? [];
            final isInitialMonth = months.indexOf(month) == _initialMonthIndex;
            return DefaultTabController(
              key: ValueKey('$month-${dates.length}'),
              length: dates.length,
              initialIndex: isInitialMonth && _initialDateIndex < dates.length
                  ? _initialDateIndex
                  : 0,
              child: Column(
                children: [
                  // حالة الرفع: كله اترفع / فيه تعديلات لسه على الجهاز (من غير نت)
                  ListenableBuilder(
                    listenable: SyncStatus.instance,
                    builder: (context, _) => _syncBanner(),
                  ),
                  if (dates.isNotEmpty)
                    Container(
                      color: AppColors.bg(Colors.white),
                      child: TabBar(
                        indicatorSize: TabBarIndicatorSize.label,
                        labelPadding: EdgeInsets.symmetric(horizontal: 15.w),
                        tabAlignment: TabAlignment.start,
                        isScrollable: true,
                        indicatorColor: const Color(0xFF82ad2e),
                        labelColor: AppColors.fg(const Color(0xFF82ad2e)),
                        unselectedLabelColor: AppColors.fg(Colors.black),
                        tabs: dates.map((date) {
                          DateTime dateTime = DateTime.parse(date);
                          String formattedDate =
                              '${dateTime.day}/${dateTime.month}';
                          return Tab(text: '$day $formattedDate');
                        }).toList(),
                      ),
                    ),
                  Expanded(
                    child: BlocBuilder<StudentCubit, StudentState>(
                      builder: (context, snapshot) {
                        if (snapshot is StudentLoading) {
                          return const Center(
                              child: CircularProgressIndicator());
                        } else if (snapshot is StudentError) {
                          return Center(
                              child: Text('خطأ: ${snapshot.message}'));
                        } else if (snapshot is StudentLoaded) {
                          final students =
                              List<StudentModel>.from(snapshot.students)
                                ..sort((a, b) => a.name.compareTo(b.name));

                          return TabBarView(
                            children: dates.map((date) {
                              final visibleStudents = students.where((student) {
                                final query = _attendanceSearch.trim().toLowerCase();
                                final matchesQuery = query.isEmpty ||
                                    student.name.toLowerCase().contains(query) ||
                                    student.code.toLowerCase().contains(query) ||
                                    student.phone.toLowerCase().contains(query);
                                final isPresent = _isPresent(student, date);
                                final matchesFilter = switch (_attendanceFilter) {
                                  'الحاضرين' => isPresent,
                                  'الغائبين' => !isPresent,
                                  _ => true,
                                };
                                return matchesQuery && matchesFilter;
                              }).toList();
                              return ListView.builder(
                                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                                itemCount: visibleStudents.length + 1,
                                itemBuilder: (context, index) {
                                  if (index == 0) {
                                    return _buildClassOverview(students, date);
                                  }
                                  if (visibleStudents.isEmpty) {
                                    return Padding(
                                      padding: EdgeInsets.all(28.r),
                                      child: Column(
                                        children: [
                                          Icon(Icons.person_search_rounded, size: 42.sp, color: AppColors.fg(const Color(0xFFB8A8D8))),
                                          SizedBox(height: 8.h),
                                          Text('لا يوجد مخدومون مطابقون للبحث أو التصفية',
                                              textAlign: TextAlign.center,
                                              style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 12.sp)),
                                        ],
                                      ),
                                    );
                                  }
                                  final student = visibleStudents[index - 1];
                                  final warningsCount =
                                      _calculateWarnings(student);
                                  final hasWarnings = _hasWarnings(student);
                                  final hasRecordedAttendance = _isPresent(student, date);
                                  student.attendance[date] ??= {};
                                  Map<String, bool> selectedOptions =
                                      student.attendance[date]!;
                                  final checkedCount = selectedOptions.entries
                                      .where((e) =>
                                          e.value &&
                                          !StudentModel.isWarningOption(e.key) &&
                                          !StudentModel.isBirthdayOption(e.key))
                                      .length;
                                  final statusColor = hasWarnings
                                      ? Colors.red.shade400
                                      : (hasRecordedAttendance
                                          ? const Color(0xFF82AD2E)
                                          : const Color(0xFFD9D3E6));
                                  return Card(
                                    margin: EdgeInsets.symmetric(horizontal: 12.w, vertical: 5.h),
                                    elevation: 0,
                                    color: AppColors.bg(Colors.white),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18.r),
                                      side: BorderSide(
                                        color: AppColors.line(hasWarnings
                                            ? Colors.red.shade200
                                            : const Color(0xFFECE8F4)),
                                      ),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        border: BorderDirectional(
                                          start: BorderSide(width: 5, color: AppColors.line(statusColor)),
                                        ),
                                      ),
                                      child: Theme(
                                        data: Theme.of(context).copyWith(
                                          dividerColor: Colors.transparent,
                                          splashColor: const Color(0x147552C8),
                                          highlightColor: const Color(0x0D7552C8),
                                        ),
                                        child: ExpansionTile(
                                          tilePadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 2.h),
                                          childrenPadding: EdgeInsets.fromLTRB(12.w, 0, 12.w, 12.h),
                                          leading: CircleAvatar(
                                            radius: 20.r,
                                            backgroundColor: AppColors.bg(hasRecordedAttendance
                                                ? const Color(0xFFEAF6E5)
                                                : const Color(0xFFF0EDF6)),
                                            child: hasRecordedAttendance
                                                ? Icon(Icons.check_rounded,
                                                    color: AppColors.fg(const Color(0xFF548B2A)), size: 21.sp)
                                                : Text(
                                                    student.name.trim().isNotEmpty ? student.name.trim()[0] : '؟',
                                                    style: TextStyle(
                                                        color: AppColors.fg(const Color(0xFF6040AD)),
                                                        fontSize: 16.sp,
                                                        fontWeight: FontWeight.bold),
                                                  ),
                                          ),
                                          title: Text(
                                            student.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                fontSize: 15.sp,
                                                fontWeight: FontWeight.w800,
                                                color: AppColors.fg(const Color(0xFF302942))),
                                          ),
                                          // سطر واحد مختصر: الحالة • الكروت • النقاط • التحذيرات.
                                          // رقم التليفون والكود وإدارة المخدوم في صفحة "بيانات المخدومين".
                                          subtitle: Padding(
                                            padding: EdgeInsets.only(top: 5.h),
                                            child: Wrap(
                                              spacing: 6.w,
                                              runSpacing: 4.h,
                                              children: [
                                                _buildStudentBadge(
                                                  hasRecordedAttendance
                                                      ? Icons.check_circle_rounded
                                                      : Icons.cancel_outlined,
                                                  hasRecordedAttendance ? 'حاضر' : 'غائب',
                                                  hasRecordedAttendance
                                                      ? const Color(0xFF548B2A)
                                                      : const Color(0xFFB4474F),
                                                  hasRecordedAttendance
                                                      ? const Color(0xFFEAF6E5)
                                                      : const Color(0xFFFFF0F0),
                                                ),
                                                // علامة "لسه مارفعش" للمخدوم ده
                                                ListenableBuilder(
                                                  listenable: SyncStatus.instance,
                                                  builder: (context, _) => SyncStatus.instance
                                                          .isPending(student.id)
                                                      ? _buildStudentBadge(
                                                          Icons.cloud_upload_outlined,
                                                          'لسه مارفعش',
                                                          const Color(0xFF9A5B00),
                                                          const Color(0xFFFFF4E0))
                                                      : const SizedBox.shrink(),
                                                ),
                                                if (checkedCount > 0)
                                                  _buildStudentBadge(Icons.style_rounded, '$checkedCount كروت',
                                                      const Color(0xFF6040AD), const Color(0xFFF1ECFA)),
                                                _buildStudentBadge(Icons.stars_rounded, '${student.points} نقطة',
                                                    const Color(0xFF98630B), const Color(0xFFFFF5D9)),
                                                if (hasWarnings)
                                                  _buildStudentBadge(Icons.warning_amber_rounded,
                                                      '$warningsCount تحذير', Colors.white, Colors.red.shade600),
                                              ],
                                            ),
                                          ),
                                          children: [
                                            Container(
                                              width: double.infinity,
                                              padding: EdgeInsets.all(10.r),
                                              decoration: BoxDecoration(
                                                color: AppColors.bg(const Color(0xFFFAF9FD)),
                                                borderRadius: BorderRadius.circular(14.r),
                                                border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
                                              ),
                                              child: _buildAttendanceOptions(student, date, selectedOptions),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              );
                            }).toList(),
                          );
                        }
                        return Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Center(child: Text('لا يوجد طلاب.')),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.bg(const Color(0xFF82ad2e)),
                                foregroundColor: AppColors.fg(Colors.white),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(13.r)),
                              ),
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (context) => AddEditStudentsScreen(
                                        classId: widget.classId),
                                  ),
                                );
                              },
                              child: const Text('اضافه مخدوم'),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildClassOverview(List<StudentModel> students, String date) {
    final warningCount = students.fold<int>(0, (sum, student) => sum + _calculateWarnings(student));
    final totalPoints = students.fold<int>(0, (sum, student) => sum + student.points);
    final dateTime = DateTime.parse(date);
    final formattedDate = DateFormat('EEEE d MMMM yyyy', 'ar').format(dateTime);
    final registered = students.where((student) => _isPresent(student, date)).length;
    final notRegistered = students.length - registered;
    final ratio = students.isEmpty ? 0.0 : registered / students.length;
    final absentPercent = students.isEmpty ? 0 : 100 - (ratio * 100).round();

    return Padding(
      padding: EdgeInsets.fromLTRB(12.w, 14.h, 12.w, 8.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(17.r),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: AppColors.grad([Color(0xFF7552C8), Color(0xFF5740A0)]),
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(22.r),
              boxShadow: [BoxShadow(color: const Color(0xFF7552C8).withOpacity(.17), blurRadius: 16, offset: const Offset(0, 7))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Container(
                    padding: EdgeInsets.all(10.r),
                    decoration: BoxDecoration(color: AppColors.bg(Colors.white.withOpacity(.15)), borderRadius: BorderRadius.circular(14.r)),
                    child: Icon(Icons.groups_rounded, color: AppColors.fg(Colors.white), size: 25.sp),
                  ),
                  SizedBox(width: 11.w),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('أهلاً بيك في فصل $_classTitle', style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 17.sp, fontWeight: FontWeight.w800)),
                    SizedBox(height: 3.h),
                    Text(formattedDate, style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 11.sp)),
                  ])),
                ]),
                // الكنيسة والاجتماع بس (اسم الفصل ويوم الاجتماع ظاهرين فوق بالفعل)
                if (_classInfo != null &&
                    (_classInfo!.churchName.isNotEmpty || _classInfo!.className.isNotEmpty)) ...[
                  SizedBox(height: 12.h),
                  Wrap(
                    spacing: 6.w,
                    runSpacing: 6.h,
                    children: [
                      if (_classInfo!.churchName.isNotEmpty)
                        _headerChip(Icons.church_rounded, 'الكنيسة: ${_classInfo!.churchName}'),
                      if (_classInfo!.className.isNotEmpty)
                        _headerChip(Icons.groups_2_rounded, 'الاجتماع: ${_classInfo!.className}'),
                    ],
                  ),
                ],
                SizedBox(height: 17.h),
                Row(children: [
                  Expanded(child: _overviewMetric('المخدومين', '${students.length}', Icons.person_rounded)),
                  Container(width: 1, height: 35.h, color: AppColors.bg(Colors.white24)),
                  Expanded(child: _overviewMetric('مجموع النقاط', '$totalPoints', Icons.stars_rounded)),
                  Container(width: 1, height: 35.h, color: AppColors.bg(Colors.white24)),
                  Expanded(child: _overviewMetric('التحذيرات', '$warningCount', Icons.warning_amber_rounded)),
                ]),
              ],
            ),
          ),
          SizedBox(height: 10.h),
          Row(children: [
            Expanded(child: _attendanceCountCard('الحاضرين', '$registered', const Color(0xFF548B2A), const Color(0xFFEAF6E5))),
            SizedBox(width: 8.w),
            Expanded(child: _attendanceCountCard('الغائبين', '$notRegistered', const Color(0xFFB4474F), const Color(0xFFFFF0F0))),
          ]),
          SizedBox(height: 10.h),
          Container(
            padding: EdgeInsets.all(12.r),
            decoration: BoxDecoration(color: AppColors.bg(Colors.white), borderRadius: BorderRadius.circular(13.r), border: Border.all(color: AppColors.line(const Color(0xFFECE8F4)))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('نسبة الحضور والغياب ${day ?? ''} ${dateTime.day}/${dateTime.month}',
                    style: TextStyle(fontSize: 12.sp, color: AppColors.fg(const Color(0xFF302942)), fontWeight: FontWeight.w700)),
                SizedBox(height: 8.h),
                ClipRRect(
                  borderRadius: BorderRadius.circular(20.r),
                  child: LinearProgressIndicator(
                    value: students.isEmpty ? 0.0 : ratio,
                    minHeight: 10.h,
                    backgroundColor: AppColors.bg(students.isEmpty ? const Color(0xFFF0EDF5) : const Color(0xFFF2C4C8)),
                    color: const Color(0xFF82AD2E),
                  ),
                ),
                SizedBox(height: 7.h),
                Row(children: [
                  Container(width: 8.w, height: 8.w, decoration: BoxDecoration(color: AppColors.bg(Color(0xFF82AD2E)), shape: BoxShape.circle)),
                  SizedBox(width: 5.w),
                  Text('حضور ${(ratio * 100).round()}%', style: TextStyle(fontSize: 12.sp, color: AppColors.fg(const Color(0xFF548B2A)), fontWeight: FontWeight.w800)),
                  const Spacer(),
                  Container(width: 8.w, height: 8.w, decoration: BoxDecoration(color: AppColors.bg(Color(0xFFE0939A)), shape: BoxShape.circle)),
                  SizedBox(width: 5.w),
                  Text('غياب $absentPercent%', style: TextStyle(fontSize: 12.sp, color: AppColors.fg(const Color(0xFFB4474F)), fontWeight: FontWeight.w800)),
                ]),
              ],
            ),
          ),
          SizedBox(height: 12.h),
          // أهم 4 أدوات + زرار "كل الأدوات" (الباقي في قائمة لوحده)
          Row(children: [
            Expanded(child: _toolButton('الافتقاد', Icons.phone_in_talk_rounded, const Color(0xFFD9558B),
                () => _openPage(FollowUpPage(classId: widget.classId)))),
            SizedBox(width: 7.w),
            Expanded(child: _toolButton('المخدومين', Icons.badge_rounded, const Color(0xFF7552C8),
                () => _openPage(StudentDetailsPage(classId: widget.classId)))),
            SizedBox(width: 7.w),
            Expanded(child: _toolButton('المسابقات', Icons.emoji_events_rounded, const Color(0xFFDE8B32),
                () => _openPage(CompetitionPage(classId: widget.classId)))),
            SizedBox(width: 7.w),
            Expanded(child: _toolButton('كل الأدوات', Icons.apps_rounded, const Color(0xFF302942),
                () => _showAllTools())),
          ]),
          SizedBox(height: 12.h),
          _buildAttendanceSearchBar(),
          SizedBox(height: 8.h),
          // فلتر + عدد المخدومين في سطر واحد
          Row(children: [
            for (final filter in const ['الكل', 'الحاضرين', 'الغائبين']) ...[
              ChoiceChip(
                label: Text(filter),
                selected: _attendanceFilter == filter,
                onSelected: (_) => setState(() => _attendanceFilter = filter),
                selectedColor: AppColors.bg(const Color(0xFFEDE7FA)),
                backgroundColor: AppColors.bg(Colors.white),
                labelStyle: TextStyle(
                  color: AppColors.fg(_attendanceFilter == filter ? const Color(0xFF6040AD) : Colors.black54),
                  fontSize: 11.sp,
                  fontWeight: _attendanceFilter == filter ? FontWeight.bold : FontWeight.w500,
                ),
                side: BorderSide(
                    color: AppColors.line(_attendanceFilter == filter ? const Color(0xFFB8A8E0) : const Color(0xFFE8E4EF))),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                visualDensity: VisualDensity.compact,
                showCheckmark: false,
              ),
              SizedBox(width: 6.w),
            ],
            const Spacer(),
            Text('${students.length} مخدوم', style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black45))),
          ]),
          SizedBox(height: 4.h),
          Text('اضغط على اسم المخدوم علشان تسجّل كروته',
              style: TextStyle(fontSize: 10.sp, color: AppColors.fg(Colors.black45))),
        ],
      ),
    );
  }

  /// زرار أداة صغير (أيقونة + اسم).
  Widget _toolButton(String label, IconData icon, Color color, VoidCallback onTap) {
    return Material(
      color: AppColors.bg(Colors.white),
      borderRadius: BorderRadius.circular(14.r),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14.r),
        child: Ink(
          padding: EdgeInsets.symmetric(vertical: 9.h),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14.r),
            border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
          ),
          child: Column(children: [
            Icon(icon, color: AppColors.fg(color), size: 22.sp),
            SizedBox(height: 4.h),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5.sp, fontWeight: FontWeight.w800, color: AppColors.fg(const Color(0xFF302942)))),
          ]),
        ),
      ),
    );
  }

  /// كل أدوات الفصل في قائمة واضحة (اسم + وصف).
  void _showAllTools() {
    final tools = <({String label, String hint, IconData icon, Color color, VoidCallback? onTap})>[
      (label: 'قائمة الافتقاد', hint: 'الغايبين، اتصال وواتساب، وتسجيل الافتقاد', icon: Icons.phone_in_talk_rounded,
          color: const Color(0xFFD9558B), onTap: () => _openPage(FollowUpPage(classId: widget.classId))),
      (label: 'أعياد الميلاد', hint: 'أعياد ميلاد الشهر وتهنئة واتساب', icon: Icons.cake_rounded,
          color: const Color(0xFFE0663B), onTap: () => _openPage(BirthdaysPage(classId: widget.classId))),
      (label: 'مواضيع الدروس', hint: 'أرشيف المواضيع اللي اتشرحت', icon: Icons.menu_book_rounded,
          color: const Color(0xFF1E8C8C), onTap: () => _openPage(LessonsPage(classId: widget.classId))),
      (label: 'المسابقات', hint: 'إضافة مسابقة ونتايج المخدومين', icon: Icons.emoji_events_rounded,
          color: const Color(0xFFDE8B32), onTap: () => _openPage(CompetitionPage(classId: widget.classId))),
      (label: 'إحصائيات الفصل', hint: 'الحضور والكروت والترتيب', icon: Icons.insights_rounded,
          color: const Color(0xFF3D7BD9), onTap: () => _openPage(ClassStatisticsPage(classId: widget.classId))),
      (label: 'بيانات المخدومين', hint: 'تعديل، نقل، تصفير أو حذف مخدوم', icon: Icons.badge_rounded,
          color: const Color(0xFF7552C8), onTap: () => _openPage(StudentDetailsPage(classId: widget.classId))),
      (label: 'إضافة مخدوم', hint: 'مخدوم جديد بحساب وكود', icon: Icons.person_add_alt_1_rounded,
          color: const Color(0xFF548B2A), onTap: () => _openPage(AddEditStudentsScreen(classId: widget.classId))),
      (label: 'تصدير Excel', hint: 'ملف بكل بيانات وحضور الفصل', icon: Icons.download_rounded,
          color: const Color(0xFF1E7B4F), onTap: _exportClassData),
      (label: _importing ? 'جارٍ الاستيراد…' : 'استيراد Excel', hint: 'إضافة مخدومين من ملف', icon: Icons.upload_file_rounded,
          color: const Color(0xFF1E7B4F), onTap: _importing ? null : _importClassData),
    ];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: AppColors.bg(Colors.white),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(sheetContext).size.height * .8),
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(12.w, 0, 12.w, 12.h),
            children: [
              Padding(
                padding: EdgeInsets.only(bottom: 8.h),
                child: Text('أدوات الفصل',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 17.sp, fontWeight: FontWeight.w800, color: AppColors.fg(const Color(0xFF302942)))),
              ),
              for (final t in tools)
                ListTile(
                  enabled: t.onTap != null,
                  onTap: t.onTap == null
                      ? null
                      : () {
                          Navigator.pop(sheetContext);
                          t.onTap!();
                        },
                  leading: Container(
                    width: 42.r,
                    height: 42.r,
                    decoration: BoxDecoration(
                      color: AppColors.bg(t.color.withOpacity(.12)),
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                    child: Icon(t.icon, color: AppColors.fg(t.color)),
                  ),
                  title: Text(t.label, style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(t.hint, style: TextStyle(fontSize: 11.5.sp)),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14.r)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _attendanceCountCard(String title, String value, Color color, Color background) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: AppColors.bg(background),
        borderRadius: BorderRadius.circular(13.r),
        border: Border.all(color: AppColors.line(color.withOpacity(.13))),
      ),
      child: Row(children: [
        Container(width: 8.w, height: 8.w, decoration: BoxDecoration(color: AppColors.bg(color), shape: BoxShape.circle)),
        SizedBox(width: 7.w),
        Expanded(child: Text(title, style: TextStyle(color: AppColors.fg(color), fontSize: 11.sp, fontWeight: FontWeight.w700))),
        Text(value, style: TextStyle(color: AppColors.fg(color), fontSize: 16.sp, fontWeight: FontWeight.w900)),
      ]),
    );
  }

  Widget _headerChip(IconData icon, String label) => Container(
        padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 5.h),
        decoration: BoxDecoration(
          color: AppColors.bg(Colors.white.withOpacity(.15)),
          borderRadius: BorderRadius.circular(10.r),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: AppColors.fg(Colors.white), size: 13.sp),
          SizedBox(width: 4.w),
          Text(label, style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 10.5.sp, fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _buildAttendanceSearchBar() {
    return TextField(
      controller: _attendanceSearchController,
      onChanged: (value) => setState(() => _attendanceSearch = value),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'ابحث عن مخدوم بالاسم أو الكود أو الهاتف',
        hintStyle: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black38)),
        prefixIcon: Icon(Icons.search_rounded, color: AppColors.fg(Color(0xFF7552C8))),
        suffixIcon: _attendanceSearch.isEmpty
            ? null
            : IconButton(
                tooltip: 'مسح البحث',
                onPressed: () {
                  _attendanceSearchController.clear();
                  setState(() => _attendanceSearch = '');
                },
                icon: const Icon(Icons.close_rounded),
              ),
        filled: true,
        fillColor: AppColors.bg(Colors.white),
        contentPadding: EdgeInsets.symmetric(vertical: 12.h, horizontal: 14.w),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15.r),
          borderSide: BorderSide(color: AppColors.line(Color(0xFFE9E4F1))),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15.r),
          borderSide: BorderSide(color: AppColors.line(Color(0xFFE9E4F1))),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15.r),
          borderSide: BorderSide(color: AppColors.line(Color(0xFF7552C8)), width: 1.4),
        ),
      ),
    );
  }

  Widget _overviewMetric(String label, String value, IconData icon) {
    return Column(children: [
      Icon(icon, color: AppColors.fg(Colors.white70), size: 18.sp),
      SizedBox(height: 4.h),
      Text(value, style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 18.sp, fontWeight: FontWeight.w800)),
      Text(label, style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 10.sp)),
    ]);
  }

  /// شريط حالة الرفع فوق قائمة المخدومين.
  Widget _syncBanner() {
    final sync = SyncStatus.instance;
    final pending = sync.hasPending;
    final Color bg;
    final Color fg;
    final IconData icon;
    final String text;
    if (pending) {
      bg = const Color(0xFFFFF4E0);
      fg = const Color(0xFF9A5B00);
      icon = Icons.cloud_upload_outlined;
      text = 'لسه مارفعش: تعديلات ${sync.pendingCount} مخدوم محفوظة على الموبايل، '
          'وهتترفع لوحدها أول ما النت يرجع. ماتمسحش التطبيق ولا بياناته.';
    } else if (sync.justSynced) {
      bg = const Color(0xFFEAF6E5);
      fg = const Color(0xFF2F6B1E);
      icon = Icons.cloud_done_rounded;
      text = 'تم رفع كل التعديلات ✓';
    } else {
      bg = const Color(0xFFEAF6E5);
      fg = const Color(0xFF426B24);
      icon = Icons.cloud_sync_rounded;
      text = 'تسجيل الحضور شغال من غير إنترنت؛ أي تعديل بيتحفظ على الموبايل ويترفع لوحده لما النت يرجع.';
    }
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 7.h),
      color: AppColors.bg(bg),
      child: Row(children: [
        Icon(icon, size: 17.sp, color: AppColors.fg(fg)),
        SizedBox(width: 7.w),
        Expanded(
          child: Text(text,
              style: TextStyle(
                  fontSize: 10.5.sp,
                  color: AppColors.fg(fg),
                  fontWeight: pending ? FontWeight.w700 : FontWeight.w500)),
        ),
      ]),
    );
  }

  Widget _buildStudentBadge(IconData icon, String label, Color foreground, Color background) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 5.h),
      decoration: BoxDecoration(color: AppColors.bg(background), borderRadius: BorderRadius.circular(9.r)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: AppColors.fg(foreground), size: 13.sp),
        SizedBox(width: 4.w),
        Text(label, style: TextStyle(color: AppColors.fg(foreground), fontSize: 10.sp, fontWeight: FontWeight.w700)),
      ]),
    );
  }

  Widget _buildAttendanceOptions(
    StudentModel student,
    String date,
    Map<String, bool> selectedOptions,
  ) {
    if (attendanceOptions == null || attendanceOptions!.isEmpty) {
      return Container(
        width: double.infinity,
        padding: EdgeInsets.all(12.r),
        decoration: BoxDecoration(
          color: AppColors.bg(const Color(0xFFF7F5FA)),
          borderRadius: BorderRadius.circular(13.r),
        ),
        child: const Text('لم يتم إعداد اختيارات الحضور لهذا الفصل بعد.'),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'اضغط على الكروت اللي تنطبق',
          style: TextStyle(fontSize: 10.5.sp, color: AppColors.fg(Colors.black45)),
        ),
        SizedBox(height: 8.h),
        Wrap(
          spacing: 8.w,
          runSpacing: 8.h,
          children: attendanceOptions!.map((rawOption) {
            final option = rawOption.toString();
            final isBirthday = option == 'عيد الميلاد' || option == 'عيد ميلاد';
            final isWarning = StudentModel.isWarningOption(option);
            final isChecked = selectedOptions[option] ??
                _checkBirthdayAuto(student, date, option);
            final activeColor = isWarning
                ? const Color(0xFFD32F2F)
                : const Color(0xFF659B35);
            final inactiveColor = isWarning
                ? const Color(0xFFFFEBEE)
                : const Color(0xFFF5F2FA);

            return ChoiceChip(
              selected: isChecked,
              showCheckmark: true,
              onSelected: isBirthday
                  ? null
                  : (value) async {
                      final previousValue = selectedOptions[option] ?? false;
                      final previousPoints = student.points;
                      final previousReason =
                          student.warningReasons[date]?[option];
                      String? reason;
                      if (isWarning && value) {
                        // عند تسجيل تحذير لازم نسأل عن السبب
                        reason = await _askWarningReason(student, option);
                        if (reason == null || !mounted) return;
                      }
                      setState(() {
                        selectedOptions[option] = value;
                        student.points = student.computePoints(_cardPoints);
                      });
                      if (isWarning) {
                        _saveWarningReason(
                            student, date, option, value ? reason : null);
                      }
                      context.read<StudentCubit>().updateAttendance(widget.classId, student,
                          cardName: option, date: date, checked: value);
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            content: Text(value
                                ? 'تم تسجيل $option لـ ${student.name}'
                                : 'تم إلغاء $option لـ ${student.name}'),
                            duration: const Duration(seconds: 5),
                            action: SnackBarAction(
                              label: 'تراجع',
                              onPressed: () {
                                setState(() {
                                  selectedOptions[option] = previousValue;
                                  student.points = previousPoints;
                                });
                                if (isWarning) {
                                  _saveWarningReason(student, date, option,
                                      previousValue ? previousReason : null);
                                }
                                context.read<StudentCubit>().updateAttendance(widget.classId, student,
                                    cardName: option, date: date, checked: previousValue);
                              },
                            ),
                          ),
                        );
                    },
              selectedColor: AppColors.bg(activeColor),
              backgroundColor: AppColors.bg(inactiveColor),
              disabledColor: isChecked ? activeColor : inactiveColor,
              side: BorderSide(
                color: AppColors.line(isChecked ? activeColor : (isWarning ? const Color(0xFFEF9A9A) : const Color(0xFFE6DFEF))),
              ),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13.r)),
              padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 7.h),
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isBirthday) ...[
                    Icon(Icons.cake_rounded, size: 16.sp, color: AppColors.fg(isChecked ? Colors.white : Colors.pink)),
                    SizedBox(width: 5.w),
                  ] else if (isWarning) ...[
                    Icon(Icons.warning_amber_rounded, size: 16.sp, color: AppColors.fg(isChecked ? Colors.white : const Color(0xFFD32F2F))),
                    SizedBox(width: 5.w),
                  ],
                  Text(
                    option,
                    style: TextStyle(
                      color: AppColors.fg(isChecked ? Colors.white : (isWarning ? const Color(0xFFC62828) : const Color(0xFF443A55))),
                      fontSize: 12.sp,
                      fontWeight: isChecked ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                  SizedBox(width: 5.w),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 1.h),
                    decoration: BoxDecoration(
                      color: AppColors.bg(isChecked
                          ? Colors.white.withOpacity(.22)
                          : (isWarning ? const Color(0xFFFFCDD2) : const Color(0xFFE9E2F6))),
                      borderRadius: BorderRadius.circular(8.r),
                    ),
                    child: Text(
                      _pointsLabel(option),
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        color: AppColors.fg(isChecked ? Colors.white : (isWarning ? const Color(0xFFC62828) : const Color(0xFF6040AD))),
                        fontSize: 10.sp,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
        ..._buildWarningReasons(student, date, selectedOptions),
      ],
    );
  }

  String _pointsLabel(String option) {
    final value = StudentModel.optionValue(option, _cardPoints);
    return value > 0 ? '+$value' : '$value';
  }

  /// عرض أسباب التحذيرات المسجلة في الاجتماع ده مع إمكانية تعديلها.
  List<Widget> _buildWarningReasons(
      StudentModel student, String date, Map<String, bool> selectedOptions) {
    final warnings = selectedOptions.entries
        .where((e) => e.value && StudentModel.isWarningOption(e.key))
        .map((e) => e.key)
        .toList();
    if (warnings.isEmpty) return const [];
    return [
      SizedBox(height: 10.h),
      ...warnings.map((option) {
        final reason = student.warningReasons[date]?[option] ?? '';
        return Container(
          width: double.infinity,
          margin: EdgeInsets.only(bottom: 6.h),
          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
          decoration: BoxDecoration(
            color: AppColors.bg(const Color(0xFFFFEBEE)),
            borderRadius: BorderRadius.circular(12.r),
            border: Border.all(color: AppColors.line(const Color(0xFFEF9A9A))),
          ),
          child: Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 16.sp, color: AppColors.fg(const Color(0xFFD32F2F))),
              SizedBox(width: 6.w),
              Expanded(
                child: Text(
                  reason.isEmpty ? '$option: لم يتم ذكر سبب' : '$option: $reason',
                  style: TextStyle(fontSize: 11.sp, color: AppColors.fg(const Color(0xFFB71C1C)), fontWeight: FontWeight.w600),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(8.r),
                onTap: () async {
                  final newReason = await _askWarningReason(student, option, initial: reason);
                  if (newReason == null || !mounted) return;
                  setState(() => _saveWarningReason(student, date, option, newReason));
                },
                child: Padding(
                  padding: EdgeInsets.all(4.r),
                  child: Icon(Icons.edit_rounded, size: 16.sp, color: AppColors.fg(const Color(0xFFD32F2F))),
                ),
              ),
            ],
          ),
        );
      }),
    ];
  }
}
