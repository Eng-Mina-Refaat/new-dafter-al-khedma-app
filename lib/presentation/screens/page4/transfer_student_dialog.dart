import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/access_repository.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:flutter/material.dart';

/// حوار نقل مخدوم لفصل آخر مع الاحتفاظ بالحساب وسجل الحضور.
Future<bool> showTransferStudentDialog(
  BuildContext context, {
  required StudentModel student,
  required String fromClassId,
  String? adminCode,
}) async {
  final classRepo = ClassRepository();
  final sourceClass = await classRepo.getClassById(fromClassId);
  final effectiveAdminCode = (adminCode?.trim().isNotEmpty == true)
      ? adminCode!.trim()
      : sourceClass?.adminCode.trim();
  var classes = <ClassModel>[];
  if (effectiveAdminCode != null && effectiveAdminCode.isNotEmpty) {
    try {
      classes = await classRepo.fetchClassesByAdminCode(effectiveAdminCode);
    } catch (_) {
      // خادم فصل (مش أمين الاجتماع): ينقل بس للفصول اللي ليه صلاحية عليها
      final grants = await AccessRepository().myClassGrants();
      for (final g in grants.where((g) => g.adminCode == effectiveAdminCode)) {
        final c = await classRepo.getClassById(g.classId);
        if (c != null) classes.add(c);
      }
    }
  }

  final targets = classes.where((c) => c.id != fromClassId).toList();
  if (targets.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('مفيش فصول تانية للنقل إليها')),
      );
    }
    return false;
  }

  ClassModel? selected = targets.first;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setLocal) {
          return AlertDialog(
            title: const Text('نقل مخدوم'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'نقل «${student.name}» لفصل تاني مع الاحتفاظ بالحساب وسجل الحضور.',
                  style: TextStyle(fontSize: 13, color: AppColors.fg(Colors.black54)),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<ClassModel>(
                  value: selected,
                  decoration: const InputDecoration(labelText: 'الفصل الوجهة'),
                  items: [
                    for (final c in targets)
                      DropdownMenuItem(
                        value: c,
                        child: Text(
                          c.shortName.isNotEmpty
                              ? '${c.shortName} — ${c.churchName}'
                              : c.className,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setLocal(() => selected = v),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: selected == null
                    ? null
                    : () => Navigator.pop(ctx, true),
                child: const Text('نقل'),
              ),
            ],
          );
        },
      );
    },
  );

  if (ok != true || selected == null || !context.mounted) return false;

  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );

  try {
    await StudentRepository().transferStudent(
      student: student,
      fromClassId: fromClassId,
      toClassId: selected!.id,
    );
    if (context.mounted) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم نقل ${student.name} إلى ${selected!.shortName.isNotEmpty ? selected!.shortName : selected!.className}',
          ),
        ),
      );
    }
    return true;
  } catch (e) {
    if (context.mounted) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('فشل النقل: $e')),
      );
    }
    return false;
  }
}
