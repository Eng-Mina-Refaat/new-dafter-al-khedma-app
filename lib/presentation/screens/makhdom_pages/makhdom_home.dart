import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/presentation/reusable_widget/card_stats_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';

class MakhdomHome extends StatelessWidget {
  final StudentModel userData;

  const MakhdomHome({super.key, required this.userData});

  @override
  Widget build(BuildContext context) {
    final warningCount = userData.attendance.values
        .expand((options) => options.entries)
        .where((entry) => entry.value && StudentModel.isWarningOption(entry.key))
        .length;
    final meetingsCount = userData.attendance.values
        .where((options) => options.values.any((checked) => checked))
        .length;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F5FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF7552C8),
        foregroundColor: Colors.white,
        centerTitle: true,
        title: const Text('تفاصيل المخدوم'),
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.all(16.r),
          children: [
            Container(
              padding: EdgeInsets.all(20.r),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF7552C8), Color(0xFF9679D5)],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                borderRadius: BorderRadius.circular(22.r),
              ),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 32.r,
                    backgroundColor: Colors.white.withOpacity(.18),
                    child: const Icon(Icons.person_rounded, color: Colors.white, size: 34),
                  ),
                  SizedBox(height: 10.h),
                  Text(userData.name, textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontSize: 20.sp, fontWeight: FontWeight.w800)),
                  SizedBox(height: 5.h),
                  Text('كود التسجيل: ${userData.code}', style: TextStyle(color: Colors.white70, fontSize: 12.sp)),
                ],
              ),
            ),
            SizedBox(height: 16.h),
            _sectionTitle('البيانات الشخصية'),
            _detailCard([
              _detailRow(Icons.phone_outlined, 'رقم الهاتف', userData.phone.isEmpty ? 'غير مسجل' : userData.phone),
              _detailRow(Icons.cake_outlined, 'تاريخ الميلاد', DateFormat('dd MMMM yyyy', 'ar').format(userData.birthDate)),
              _detailRow(Icons.notes_outlined, 'ملاحظات', userData.details.isEmpty ? 'لا توجد ملاحظات' : userData.details),
            ]),
            SizedBox(height: 16.h),
            _sectionTitle('إحصائياتك'),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 8.w,
              mainAxisSpacing: 8.h,
              childAspectRatio: 1.05,
              children: [
                _statCard('النقاط', '${userData.points}', Icons.stars_rounded, const Color(0xFFB7791F)),
                _statCard('الاجتماعات', '$meetingsCount', Icons.event_available_rounded, const Color(0xFF548B2A)),
                _statCard('التحذيرات', '$warningCount', Icons.warning_amber_rounded, Colors.red.shade700),
              ],
            ),
            SizedBox(height: 16.h),
            _sectionTitle('الكروت اللي حصلت عليها'),
            FutureBuilder<ClassModel?>(
              future: ClassRepository().getClassById(userData.classId),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(12),
                    child: LinearProgressIndicator(minHeight: 2),
                  );
                }
                return CardStatsSection(
                  student: userData,
                  options: snapshot.data?.attendanceOptions ?? const [],
                  onDeleteWarning: (date, option) {
                    // TODO: Implement warning deletion for makhdom
                    // For now, show a message
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('حذف التحذيرات متاح للأدمن والخادم فقط')),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) => Padding(
    padding: EdgeInsets.only(bottom: 9.h),
    child: Text(title, style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w800, color: const Color(0xFF302942))),
  );

  Widget _detailCard(List<Widget> children) => Container(
    padding: EdgeInsets.all(15.r),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17.r)),
    child: Column(children: children),
  );

  Widget _detailRow(IconData icon, String label, String value) => Padding(
    padding: EdgeInsets.symmetric(vertical: 8.h),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 19.sp, color: const Color(0xFF7552C8)),
      SizedBox(width: 9.w),
      SizedBox(width: 92.w, child: Text(label, style: TextStyle(fontSize: 11.sp, color: Colors.black54))),
      Expanded(child: Text(value, style: TextStyle(fontSize: 12.sp, color: const Color(0xFF302942), fontWeight: FontWeight.w600))),
    ]),
  );

  Widget _statCard(String label, String value, IconData icon, Color color) => Container(
    padding: EdgeInsets.all(10.r),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16.r), border: Border.all(color: color.withOpacity(.13))),
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Container(width: 34.r, height: 34.r, decoration: BoxDecoration(color: color.withOpacity(.10), borderRadius: BorderRadius.circular(11.r)), child: Icon(icon, color: color, size: 19.sp)),
      SizedBox(height: 6.h),
      Text(value, style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.w900, color: const Color(0xFF302942))),
      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.sp, color: Colors.black54)),
    ]),
  );
}
