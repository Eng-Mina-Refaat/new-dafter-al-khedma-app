import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// نتيجة نافذة إدارة الكروت: الكروت بالترتيب + نقاط كل كارت.
class ManageCardsResult {
  final List<String> options;
  final Map<String, int> cardPoints;

  const ManageCardsResult(this.options, this.cardPoints);
}

class _CardRow {
  String name;
  final TextEditingController points;

  _CardRow(this.name, int value) : points = TextEditingController(text: '$value');
}

/// نافذة إدارة كروت الفصل: تعديل النقاط، حذف كارت، وإضافة كارت جديد.
///
/// حذف الكارت بيشيله من التسجيل في الاجتماعات الجاية بس،
/// والكروت اللي اتسجلت قبل كده للمخدومين بتفضل محفوظة ونقاطها زي ما هي.
Future<ManageCardsResult?> showManageCardsDialog(
        BuildContext context, ClassModel classModel) =>
    showCardsEditorDialog(
      context,
      title: 'كروت ${classModel.shortName}',
      options: classModel.attendanceOptions,
      cardPoints: classModel.cardPoints,
    );

/// نفس النافذة لأي مجموعة كروت (مثلًا كروت الخدام).
Future<ManageCardsResult?> showCardsEditorDialog(
  BuildContext context, {
  required String title,
  required List<String> options,
  required Map<String, int> cardPoints,
}) {
  const purple = Color(0xFF7552C8);
  const red = Color(0xFFD32F2F);
  const ink = Color(0xFF302942);

  final rows = options
      .map((option) =>
          _CardRow(option, StudentModel.optionValue(option, cardPoints).abs()))
      .toList();
  final removed = <String>[];
  final newName = TextEditingController();
  final newPoints = TextEditingController(text: '1');
  String? error;

  return showDialog<ManageCardsResult>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) {
        void addCard() {
          final name = newName.text.trim();
          if (name.isEmpty) {
            setDialogState(() => error = 'اكتب اسم الكارت');
            return;
          }
          if (rows.any((r) => r.name == name)) {
            setDialogState(() => error = 'الكارت ده موجود بالفعل');
            return;
          }
          setDialogState(() {
            rows.add(_CardRow(name, int.tryParse(newPoints.text.trim()) ?? 1));
            removed.remove(name);
            newName.clear();
            newPoints.text = '1';
            error = null;
          });
        }

        return AlertDialog(
          icon: const Icon(Icons.style_rounded, color: purple),
          title: Text(title, textAlign: TextAlign.center),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: [
                const Text(
                  'عدّل نقاط كل كارت، أو احذف كارت مش مستخدم، أو ضيف كارت جديد. '
                  'كروت التحذير بتخصم النقاط. حذف الكارت مش بيمسح التسجيلات القديمة.',
                  style: TextStyle(fontSize: 12, color: Colors.black54, height: 1.5),
                ),
                const SizedBox(height: 12),
                if (rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('مفيش كروت. ضيف كارت واحد على الأقل.',
                        style: TextStyle(color: red, fontWeight: FontWeight.bold)),
                  ),
                ...rows.map((row) {
                  final isWarning = StudentModel.isWarningOption(row.name);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: isWarning ? const Color(0xFFFFF5F5) : const Color(0xFFF8F6FB),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(isWarning ? Icons.warning_amber_rounded : Icons.style_rounded,
                            color: isWarning ? red : purple, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(row.name,
                              style: const TextStyle(fontWeight: FontWeight.bold, color: ink)),
                        ),
                        SizedBox(
                          width: 72,
                          child: TextField(
                            controller: row.points,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            style: TextStyle(
                                fontWeight: FontWeight.bold, color: isWarning ? red : ink),
                            decoration: InputDecoration(
                              isDense: true,
                              prefixText: isWarning ? '- ' : '+ ',
                              contentPadding:
                                  const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'حذف الكارت',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.delete_outline_rounded, color: red),
                          onPressed: () => setDialogState(() {
                            rows.remove(row);
                            removed.add(row.name);
                          }),
                        ),
                      ],
                    ),
                  );
                }),
                if (removed.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('هيتم حذف: ${removed.join('، ')}',
                        style: const TextStyle(color: red, fontSize: 12)),
                  ),
                const Divider(height: 20),
                const Text('إضافة كارت جديد',
                    style: TextStyle(fontWeight: FontWeight.bold, color: ink)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: newName,
                        style: const TextStyle(color: ink),
                        decoration: const InputDecoration(
                          isDense: true,
                          hintText: 'اسم الكارت',
                        ),
                        onSubmitted: (_) => addCard(),
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 60,
                      child: TextField(
                        controller: newPoints,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        style: const TextStyle(color: ink, fontWeight: FontWeight.bold),
                        decoration: const InputDecoration(isDense: true, hintText: 'نقاط'),
                      ),
                    ),
                    IconButton.filled(
                      tooltip: 'إضافة',
                      style: IconButton.styleFrom(backgroundColor: purple),
                      onPressed: addCard,
                      icon: const Icon(Icons.add_rounded, color: Colors.white),
                    ),
                  ],
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(error!, style: const TextStyle(color: red, fontSize: 12)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: rows.isEmpty
                  ? null
                  : () {
                      // بنحتفظ بنقاط الكروت المحذوفة علشان نقاط المخدومين القديمة ماتتغيرش
                      final points = Map<String, int>.from(cardPoints);
                      for (final name in removed) {
                        points.putIfAbsent(name, () => StudentModel.optionValue(name));
                      }
                      for (final row in rows) {
                        final value = int.tryParse(row.points.text.trim()) ?? 1;
                        points[row.name] =
                            StudentModel.isWarningOption(row.name) ? -value.abs() : value;
                      }
                      Navigator.pop(
                        dialogContext,
                        ManageCardsResult(rows.map((r) => r.name).toList(), points),
                      );
                    },
              child: const Text('حفظ'),
            ),
          ],
        );
      },
    ),
  );
}
