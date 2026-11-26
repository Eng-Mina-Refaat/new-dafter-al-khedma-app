import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class ArchiveHistoryPage extends StatelessWidget {
  final String classId;
  const ArchiveHistoryPage({super.key, required this.classId});

  @override
  Widget build(BuildContext context) {
    final archives = FirebaseFirestore.instance
        .collection('classes')
        .doc(classId)
        .collection('archives')
        .orderBy('year', descending: true);
    return Scaffold(
      appBar: AppBar(title: const Text('أرشيف الحضور')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: archives.snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return const Center(child: Text('تعذر تحميل الأرشيف'));
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) return const Center(child: Text('لا توجد سنوات مؤرشفة حتى الآن'));
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final archive = docs[index];
              final data = archive.data();
              final year = data['year']?.toString() ?? archive.id;
              final count = (data['studentsCount'] as num?)?.toInt() ?? 0;
              return Card(
                child: ExpansionTile(
                  leading: const CircleAvatar(child: Icon(Icons.archive_outlined)),
                  title: Text('سنة $year', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('$count مخدوم لديهم سجلات حضور محفوظة'),
                  children: [
                    SizedBox(
                      height: 260,
                      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                        stream: archive.reference.collection('students').snapshots(),
                        builder: (context, studentsSnapshot) {
                          if (!studentsSnapshot.hasData) return const Center(child: CircularProgressIndicator());
                          final students = studentsSnapshot.data!.docs;
                          if (students.isEmpty) return const Center(child: Text('لا توجد سجلات في هذا الأرشيف'));
                          return ListView.builder(
                            itemCount: students.length,
                            itemBuilder: (context, studentIndex) {
                              final student = students[studentIndex].data();
                              final attendance = student['attendance'];
                              final dates = attendance is Map ? attendance.keys.length : 0;
                              return ListTile(
                                dense: true,
                                leading: const Icon(Icons.person_outline),
                                title: Text(student['name']?.toString() ?? 'مخدوم بدون اسم'),
                                subtitle: Text('$dates اجتماعات محفوظة'),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
