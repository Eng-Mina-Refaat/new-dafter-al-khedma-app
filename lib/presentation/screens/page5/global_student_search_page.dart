import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:flutter/material.dart';

/// بحث سريع على مستوى اجتماع أمين الاجتماع الحالي.
class GlobalStudentSearchPage extends StatefulWidget {
  final List<ClassModel> classes;
  const GlobalStudentSearchPage({super.key, required this.classes});

  @override
  State<GlobalStudentSearchPage> createState() => _GlobalStudentSearchPageState();
}

class _GlobalStudentSearchPageState extends State<GlobalStudentSearchPage> {
  final _controller = TextEditingController();
  bool _loading = true;
  String? _error;
  final List<({StudentModel student, ClassModel classInfo})> _all = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final repo = StudentRepository();
      for (final c in widget.classes) {
        final students = await repo.getStudents(c.id);
        _all.addAll(students.map((s) => (student: s, classInfo: c)));
      }
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (mounted) setState(() { _error = '$e'; _loading = false; });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _controller.text.trim().toLowerCase();
    final results = _all.where((x) => q.isEmpty ||
        x.student.name.toLowerCase().contains(q) ||
        x.student.code.toLowerCase().contains(q) ||
        x.student.phone.toLowerCase().contains(q) ||
        x.classInfo.shortName.toLowerCase().contains(q)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('بحث في مخدومين الاجتماع')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _controller,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'ابحث بالاسم أو الكود أو رقم الهاتف أو الفصل',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(icon: const Icon(Icons.clear), onPressed: () { _controller.clear(); setState(() {}); }),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ),
        Expanded(child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Text('تعذر تحميل المخدومين: $_error'))
                : results.isEmpty
                    ? const Center(child: Text('لا توجد نتائج مطابقة'))
                    : ListView.separated(
                        itemCount: results.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final r = results[i];
                          return ListTile(
                            leading: const CircleAvatar(child: Icon(Icons.person)),
                            title: Text(r.student.name),
                            subtitle: Text('${r.classInfo.shortName} • ${r.classInfo.churchName}\nالكود: ${r.student.code}  |  النقاط: ${r.student.points}'),
                            isThreeLine: true,
                          );
                        },
                      )),
      ]),
    );
  }
}
