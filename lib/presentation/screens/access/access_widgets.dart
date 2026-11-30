import 'dart:async';

import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/church_names.dart';
import 'package:absence_management/data/models/access_models.dart';
import 'package:absence_management/data/repo/access_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// ألوان صفحات الصلاحيات.
class AccessUi {
  AccessUi._();

  static const Color purple = Color(0xFF7552C8);
  static const Color ink = Color(0xFF302942);
  static const Color green = Color(0xFF548B2A);
  static const Color red = Color(0xFFC94B55);
  static const Color orange = Color(0xFFD08A1E);
  static const Color blue = Color(0xFF3D7BD9);
  static const Color background = Color(0xFFF6F5FA);

  static void snack(BuildContext context, String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  static Future<bool> confirm(
    BuildContext context, {
    required String title,
    required String message,
    String ok = 'تأكيد',
    Color color = purple,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.bg(color)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ok),
          ),
        ],
      ),
    );
    return result == true;
  }

  /// تأكيد لحاجة مابترجعش (مسح): لازم يكتب كلمة "حذف".
  static Future<bool> confirmDelete(
    BuildContext context, {
    required String title,
    required String message,
  }) async {
    final controller = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          icon: Icon(Icons.delete_forever_rounded, color: AppColors.fg(red)),
          title: Text(title),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(message, style: TextStyle(height: 1.6, color: AppColors.fg(red), fontWeight: FontWeight.w600)),
              SizedBox(height: 12.h),
              Text('اكتب كلمة «حذف» علشان تأكد:', style: TextStyle(fontSize: 12.sp)),
              TextField(
                controller: controller,
                onChanged: (_) => setLocal(() {}),
                textAlign: TextAlign.center,
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.bg(red)),
              onPressed: controller.text.trim() == 'حذف' ? () => Navigator.pop(ctx, true) : null,
              child: const Text('امسح نهائيًا'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result == true;
  }

  /// شاشة انتظار أثناء عملية طويلة.
  static void showBusy(BuildContext context, String text) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(children: [
            const CircularProgressIndicator(),
            SizedBox(width: 16.w),
            Expanded(child: Text(text)),
          ]),
        ),
      ),
    );
  }

  static Future<void> info(BuildContext context, String title, String message) => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(message)),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام'))],
        ),
      );

  static Widget card({required Widget child, EdgeInsetsGeometry? margin}) => Container(
        margin: margin ?? EdgeInsets.only(bottom: 12.h),
        padding: EdgeInsets.all(14.r),
        decoration: BoxDecoration(
          color: AppColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(18.r),
          border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
        ),
        child: child,
      );

  static Widget sourceChip(String source) {
    final label = AccessSource.label(source);
    if (label.isEmpty) return const SizedBox.shrink();
    final color = switch (source) {
      AccessSource.legacy => orange,
      AccessSource.creator => blue,
      AccessSource.request => green,
      _ => purple,
    };
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 2.h),
      decoration: BoxDecoration(
        color: AppColors.bg(color.withOpacity(.12)),
        borderRadius: BorderRadius.circular(8.r),
      ),
      child: Text(label,
          style: TextStyle(fontSize: 10.sp, fontWeight: FontWeight.w700, color: AppColors.fg(color))),
    );
  }

  /// سطر خادم: الاسم + التليفون + مصدر الصلاحية + زرار شيل.
  static Widget servantRow({
    required String name,
    required String phone,
    required String source,
    VoidCallback? onRemove,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4.h),
      child: Row(children: [
        CircleAvatar(
          radius: 15.r,
          backgroundColor: AppColors.bg(purple.withOpacity(.12)),
          child: Icon(Icons.person_rounded, size: 17.sp, color: AppColors.fg(purple)),
        ),
        SizedBox(width: 9.w),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name.isEmpty ? 'خادم' : name,
                style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w700, color: AppColors.fg(ink))),
            Row(children: [
              if (phone.isNotEmpty)
                Text(phone, style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54))),
              if (phone.isNotEmpty) SizedBox(width: 6.w),
              sourceChip(source),
            ]),
          ]),
        ),
        if (onRemove != null)
          IconButton(
            tooltip: 'شيل الصلاحية',
            onPressed: onRemove,
            icon: Icon(Icons.person_remove_alt_1_rounded, color: AppColors.fg(red), size: 20.sp),
          ),
      ]),
    );
  }
}

/// اختيار خادم بالاسم أو التليفون.
/// - الأدمن: بيدوّر في كل الخدام (بالاسم أو التليفون أو الإيميل).
/// - أمين الاجتماع: خدام اجتماعه [adminCode] بس.
/// [churchId] = كنيسة الاجتماع (علشان نعلّم اللي من كنيسة تانية).
/// [existing] = اللي متضافين بالفعل (بيظهروا بس مش بيتختاروا).
Future<ServantLookup?> showServantPicker(
  BuildContext context, {
  required String title,
  String churchId = '',
  String adminCode = '',
  bool isAdmin = false,
  Set<String> existing = const {},
}) {
  return showModalBottomSheet<ServantLookup>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ServantPickerSheet(
      title: title,
      churchId: churchId,
      adminCode: adminCode,
      isAdmin: isAdmin,
      existing: existing,
    ),
  );
}

class _ServantPickerSheet extends StatefulWidget {
  final String title;
  final String churchId;
  final String adminCode;
  final bool isAdmin;
  final Set<String> existing;

  const _ServantPickerSheet({
    required this.title,
    required this.churchId,
    required this.adminCode,
    required this.isAdmin,
    required this.existing,
  });

  @override
  State<_ServantPickerSheet> createState() => _ServantPickerSheetState();
}

class _ServantPickerSheetState extends State<_ServantPickerSheet> {
  final TextEditingController _controller = TextEditingController();
  final AccessRepository _repo = AccessRepository();
  List<ServantLookup> _candidates = const [];
  final Map<String, ServantLookup> _remote = {};
  bool _loadingCandidates = true;
  bool _searching = false;
  Timer? _debounce;
  int _searchToken = 0;

  @override
  void initState() {
    super.initState();
    _repo
        .servantCandidates(isAdmin: widget.isAdmin, adminCode: widget.adminCode)
        .then((list) {
      if (mounted) {
        setState(() {
          _candidates = list;
          _loadingCandidates = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  static String _norm(String s) => normalizeChurchName(s);

  void _onChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    final q = value.trim();
    // أمين الاجتماع بيدوّر في خدام اجتماعه بس (على الجهاز) — البحث في كل الخدام للأدمن
    if (q.length < 2 || !widget.isAdmin) {
      setState(() {
        _remote.clear();
        _searching = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 450), () => _searchRemote(q));
  }

  Future<void> _searchRemote(String q) async {
    final token = ++_searchToken;
    setState(() => _searching = true);
    final looksLikeContact = q.contains('@') || RegExp(r'^[+0-9 ]{6,}$').hasMatch(q);
    final results = await Future.wait([
      _repo.searchServantsByName(q),
      if (looksLikeContact) _repo.findServants(q),
    ]);
    if (!mounted || token != _searchToken) return;
    setState(() {
      _remote
        ..clear()
        ..addEntries(results.expand((l) => l).map((s) => MapEntry(s.uid, s)));
      _searching = false;
    });
  }

  List<ServantLookup> get _results {
    final q = _controller.text.trim();
    if (q.isEmpty) return _candidates;
    final nq = _norm(q);
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    bool matches(ServantLookup s) =>
        _norm(s.name).contains(nq) ||
        s.email.toLowerCase().contains(q.toLowerCase()) ||
        (digits.length >= 3 && s.phone.replaceAll(RegExp(r'[^0-9]'), '').contains(digits));
    final map = <String, ServantLookup>{
      for (final s in _candidates.where(matches)) s.uid: s,
      for (final s in _remote.values) s.uid: s,
    };
    final list = map.values.toList()
      ..sort((a, b) {
        // اللي اسمه بيبدأ بالكلمة الأول
        final aStarts = _norm(a.name).startsWith(nq) ? 0 : 1;
        final bStarts = _norm(b.name).startsWith(nq) ? 0 : 1;
        if (aStarts != bStarts) return aStarts.compareTo(bStarts);
        return a.name.compareTo(b.name);
      });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    final query = _controller.text.trim();
    final height = MediaQuery.of(context).size.height * .86;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: AppColors.bg(AccessUi.background),
          borderRadius: BorderRadius.vertical(top: Radius.circular(26.r)),
        ),
        child: Column(children: [
          SizedBox(height: 10.h),
          Container(
            width: 42.w,
            height: 4.h,
            decoration: BoxDecoration(
              color: AppColors.bg(Colors.black26),
              borderRadius: BorderRadius.circular(4.r),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16.w, 12.h, 8.w, 4.h),
            child: Row(children: [
              Icon(Icons.person_search_rounded, color: AppColors.fg(AccessUi.purple)),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(widget.title,
                    style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w800, color: AppColors.fg(AccessUi.ink))),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: AppColors.fg(Colors.black54)),
              ),
            ]),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16.w),
            child: TextField(
              controller: _controller,
              autofocus: true,
              onChanged: _onChanged,
              textInputAction: TextInputAction.search,
              style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w600, color: AppColors.fg(AccessUi.ink)),
              decoration: InputDecoration(
                hintText: widget.isAdmin
                    ? 'اكتب اسم الخادم أو تليفونه أو إيميله'
                    : 'اكتب اسم الخادم أو تليفونه',
                filled: true,
                fillColor: AppColors.bg(Colors.white),
                prefixIcon: Icon(Icons.search_rounded, color: AppColors.fg(AccessUi.purple)),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _controller.clear();
                          _onChanged('');
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
                contentPadding: EdgeInsets.symmetric(vertical: 14.h),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16.r),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16.r),
                  borderSide: BorderSide(color: AppColors.line(const Color(0xFFE6E0F2))),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16.r),
                  borderSide: BorderSide(color: AppColors.line(AccessUi.purple), width: 1.5),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(18.w, 8.h, 18.w, 4.h),
            child: Row(children: [
              Expanded(
                child: Text(
                  query.isEmpty
                      ? (widget.isAdmin ? 'كل الخدام المتوافق عليهم' : 'خدام الاجتماع')
                      : 'النتايج (${results.length})',
                  style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w700, color: AppColors.fg(Colors.black54)),
                ),
              ),
              if (_searching || _loadingCandidates)
                SizedBox(width: 16.r, height: 16.r, child: const CircularProgressIndicator(strokeWidth: 2)),
            ]),
          ),
          Expanded(
            child: results.isEmpty
                ? _empty(query)
                : ListView.builder(
                    padding: EdgeInsets.fromLTRB(14.w, 4.h, 14.w, 20.h),
                    itemCount: results.length,
                    itemBuilder: (_, i) => _resultTile(results[i]),
                  ),
          ),
        ]),
      ),
    );
  }

  Widget _empty(String query) {
    if (_loadingCandidates || _searching) return const SizedBox.shrink();
    return Center(
      child: Padding(
        padding: EdgeInsets.all(28.r),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(query.isEmpty ? Icons.groups_rounded : Icons.search_off_rounded,
              size: 46.sp, color: AppColors.fg(AccessUi.purple.withOpacity(.45))),
          SizedBox(height: 10.h),
          Text(
            query.isEmpty
                ? (widget.isAdmin ? 'اكتب اسم الخادم علشان تدوّر عليه' : 'لسه مفيش خدام في الاجتماع')
                : 'مفيش خادم بالاسم ده',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w700, color: AppColors.fg(AccessUi.ink)),
          ),
          SizedBox(height: 6.h),
          Text(
            widget.isAdmin
                ? 'لازم يكون عامل حساب في التطبيق والأدمن وافق عليه. '
                    'لو مش لاقيه بالاسم جرّب رقم تليفونه.'
                : 'هنا بيظهر خدام اجتماعك بس. الخادم الجديد يكتب كود الفصل من «انضم لفصل بالكود» '
                    'وطلبه هيوصلك في «الطلبات»، أو الأدمن يضيفه.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.sp, height: 1.5, color: AppColors.fg(Colors.black54)),
          ),
        ]),
      ),
    );
  }

  Widget _resultTile(ServantLookup s) {
    final already = widget.existing.contains(s.uid);
    // العلامات دي للأدمن بس (أمين الاجتماع بيشوف خدام اجتماعه أصلًا)
    final otherChurch = widget.isAdmin &&
        s.homeChurchId.isNotEmpty && widget.churchId.isNotEmpty && s.homeChurchId != widget.churchId;
    final isNew = widget.isAdmin && s.homeChurchId.isEmpty;
    final name = s.name.isEmpty ? s.email : s.name;
    final initial = name.isEmpty ? '؟' : name.characters.first;
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: Material(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16.r),
        child: InkWell(
          borderRadius: BorderRadius.circular(16.r),
          onTap: already ? null : () => Navigator.pop(context, s),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
            child: Row(children: [
              CircleAvatar(
                radius: 21.r,
                backgroundColor: AppColors.bg(AccessUi.purple.withOpacity(.12)),
                child: Text(initial,
                    style: TextStyle(
                        fontSize: 16.sp, fontWeight: FontWeight.w800, color: AppColors.fg(AccessUi.purple))),
              ),
              SizedBox(width: 11.w),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w800, color: AppColors.fg(AccessUi.ink))),
                  if (s.phone.isNotEmpty || s.email.isNotEmpty)
                    Text(
                      [s.phone, s.email].where((e) => e.isNotEmpty).join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54)),
                    ),
                  if (already || otherChurch || isNew) ...[
                    SizedBox(height: 4.h),
                    Wrap(spacing: 5.w, children: [
                      if (already) _tag('متضاف بالفعل', AccessUi.green),
                      if (otherChurch) _tag('من كنيسة تانية', AccessUi.orange),
                      if (isNew && !already) _tag('خادم جديد', AccessUi.blue),
                    ]),
                  ],
                ]),
              ),
              SizedBox(width: 8.w),
              already
                  ? Icon(Icons.check_circle_rounded, color: AppColors.fg(AccessUi.green))
                  : FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.bg(AccessUi.purple),
                        padding: EdgeInsets.symmetric(horizontal: 14.w),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => Navigator.pop(context, s),
                      child: const Text('إضافة'),
                    ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _tag(String text, Color color) => Container(
        padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 2.h),
        decoration: BoxDecoration(
          color: AppColors.bg(color.withOpacity(.12)),
          borderRadius: BorderRadius.circular(8.r),
        ),
        child: Text(text, style: TextStyle(fontSize: 10.sp, fontWeight: FontWeight.w700, color: AppColors.fg(color))),
      );
}

/// اختيار اجتماع من قايمة.
Future<ChurchMeeting?> showMeetingPicker(
  BuildContext context, {
  required String title,
  required List<ChurchMeeting> meetings,
}) {
  return showDialog<ChurchMeeting>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 340.w,
        height: 380.h,
        child: meetings.isEmpty
            ? const Center(child: Text('مفيش اجتماعات متسجلة'))
            : ListView(children: [
                for (final m in meetings)
                  ListTile(
                    leading: const Icon(Icons.account_tree_rounded),
                    title: Text('اجتماع ${m.name}'),
                    subtitle: Text('${m.churchName} • الكود ${m.adminCode}'),
                    onTap: () => Navigator.pop(ctx, m),
                  ),
              ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء'))],
    ),
  );
}
