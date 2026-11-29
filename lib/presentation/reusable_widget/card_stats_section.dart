import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// إحصائيات الكروت اللي حصل عليها المخدوم (اسم الكارت + عدد المرات)
/// ومعاها قائمة التحذيرات وأسبابها. للعرض فقط.
class CardStatsSection extends StatelessWidget {
  final StudentModel student;

  /// كروت الفصل بالترتيب (اختياري). لو موجودة بتظهر حتى الكروت اللي عددها صفر.
  final List<String> options;

  /// لو اتحددت، بيظهر زرار حذف جنب كل تحذير (للخادم/الأدمن بس).
  /// بيتم استدعاؤها بعد تأكيد الحذف بتاريخ التحذير واسم الكارت.
  final Future<void> Function(String date, String option)? onDeleteWarning;

  const CardStatsSection({
    super.key,
    required this.student,
    this.options = const [],
    this.onDeleteWarning,
  });

  static const Color _ink = Color(0xFF302942);
  static const Color _purple = Color(0xFF7552C8);
  static const Color _red = Color(0xFFD32F2F);

  @override
  Widget build(BuildContext context) {
    final counts = student.cardCounts();
    final ordered = <String>[
      ...options,
      ...counts.keys.where((key) => !options.contains(key)),
    ];
    final warnings = student.warningsList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (ordered.isEmpty)
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(14.r),
            decoration: BoxDecoration(
              color: AppColors.bg(Colors.white),
              borderRadius: BorderRadius.circular(16.r),
            ),
            child: Text('لم يتم تسجيل أي كروت حتى الآن',
                style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 12.sp)),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: AppColors.bg(Colors.white),
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(color: AppColors.line(const Color(0xFFEDEAF3))),
            ),
            child: Column(
              children: [
                for (var i = 0; i < ordered.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: AppColors.lineN(Color(0xFFF0EDF5))),
                  _cardRow(ordered[i], counts[ordered[i]] ?? 0),
                ],
              ],
            ),
          ),
        if (warnings.isNotEmpty) ...[
          SizedBox(height: 14.h),
          Text('التحذيرات وأسبابها',
              style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
          SizedBox(height: 8.h),
          ...warnings.map((w) => Container(
                width: double.infinity,
                margin: EdgeInsets.only(bottom: 7.h),
                padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
                decoration: BoxDecoration(
                  color: AppColors.bg(const Color(0xFFFFEBEE)),
                  borderRadius: BorderRadius.circular(13.r),
                  border: Border.all(color: AppColors.line(const Color(0xFFEF9A9A))),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.warning_amber_rounded, color: AppColors.fg(_red), size: 18.sp),
                    SizedBox(width: 8.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${w.option} • ${_formatDate(w.date)}',
                              style: TextStyle(
                                  fontSize: 12.sp, fontWeight: FontWeight.w800, color: AppColors.fg(const Color(0xFFB71C1C)))),
                          SizedBox(height: 3.h),
                          Text(w.reason.isEmpty ? 'لم يتم ذكر سبب' : w.reason,
                              style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black87), height: 1.4)),
                        ],
                      ),
                    ),
                    if (onDeleteWarning != null)
                      InkWell(
                        borderRadius: BorderRadius.circular(20.r),
                        onTap: () => _confirmDelete(context, w.date, w.option),
                        child: Padding(
                          padding: EdgeInsets.all(4.r),
                          child: Icon(Icons.delete_outline_rounded,
                              color: AppColors.fg(_red), size: 20.sp),
                        ),
                      ),
                  ],
                ),
              )),
        ],
      ],
    );
  }

  Future<void> _confirmDelete(
      BuildContext context, String date, String option) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(Icons.delete_outline_rounded, color: AppColors.fg(_red)),
        title: const Text('حذف التحذير'),
        content: Text(
            'هيتم حذف تحذير «$option» بتاريخ ${_formatDate(date)} وسببه، وترجع النقاط اللي اتخصمت. باقي التحذيرات مش هتتأثر.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.bg(_red)),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حذف التحذير'),
          ),
        ],
      ),
    );
    if (ok == true) await onDeleteWarning?.call(date, option);
  }

  static String _formatDate(String date) {
    final parsed = DateTime.tryParse(date);
    if (parsed == null) return date;
    return '${parsed.day}/${parsed.month}/${parsed.year}';
  }

  Widget _cardRow(String option, int count) {
    final isWarning = StudentModel.isWarningOption(option);
    final isBirthday = StudentModel.isBirthdayOption(option);
    final color = isWarning
        ? _red
        : isBirthday
            ? Colors.pink
            : _purple;
    final icon = isWarning
        ? Icons.warning_amber_rounded
        : isBirthday
            ? Icons.cake_rounded
            : Icons.style_rounded;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
      child: Row(
        children: [
          Container(
            width: 34.r,
            height: 34.r,
            decoration: BoxDecoration(
              color: AppColors.bg(color.withOpacity(.10)),
              borderRadius: BorderRadius.circular(11.r),
            ),
            child: Icon(icon, color: AppColors.fg(color), size: 18.sp),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Text(option,
                style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w700, color: AppColors.fg(_ink))),
          ),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 4.h),
            decoration: BoxDecoration(
              color: AppColors.bg(count == 0 ? const Color(0xFFF3F1F6) : color.withOpacity(.12)),
              borderRadius: BorderRadius.circular(20.r),
            ),
            child: Text(
              '$count ${count == 1 ? 'مرة' : 'مرات'}',
              style: TextStyle(
                fontSize: 12.sp,
                fontWeight: FontWeight.w800,
                color: AppColors.fg(count == 0 ? Colors.black45 : color),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
