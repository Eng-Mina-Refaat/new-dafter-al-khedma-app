// ignore_for_file: use_build_context_synchronously

import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/appearance.dart';
import 'package:absence_management/data/models/access_models.dart';
import 'package:absence_management/data/repo/access_repository.dart';
import 'package:absence_management/presentation/screens/page0/splash_page.dart';
import 'package:absence_management/presentation/reusable_widget/auth_widgets.dart';
import 'package:flutter/material.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

class PreregisteredPage extends StatefulWidget {
  const PreregisteredPage({super.key});

  @override
  State<PreregisteredPage> createState() => _PreregisteredPageState();
}

class _PreregisteredPageState extends State<PreregisteredPage> {
  final TextEditingController classCodeController = TextEditingController();
  ClassRepository? repository;
  bool isLoading = false;

  @override
  void initState() {
    repository = ClassRepository();
    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
    classCodeController.clear();
    classCodeController.dispose();
  }

  /// طلب الانضمام اللي اتبعت (بنتابع حالته لحظة بلحظة).
  Stream<AccessRequest?>? _requestStream;

  /// بيبعت طلب انضمام بالكود: السيرفر بيتأكد منه ويبعته لأمين الاجتماع.
  /// الكود لوحده مابيدخّلش الفصل — لازم موافقة أمين الاجتماع أو الأدمن.
  void showStudents() async {
    if (isLoading) return;
    final classCode = classCodeController.text.trim();
    if (classCode.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('من فضلك اكتب الكود.')),
      );
      return;
    }
    setState(() => isLoading = true);
    try {
      final id = await AccessRepository().submitCodeRequest(classCode);
      if (!mounted) return;
      setState(() => _requestStream = AccessRepository().watchRequest(id));
      FocusScope.of(context).unfocus();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر إرسال الطلب: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Widget _requestStatus() {
    final stream = _requestStream;
    if (stream == null) return const SizedBox.shrink();
    return StreamBuilder<AccessRequest?>(
      stream: stream,
      builder: (context, snap) {
        final r = snap.data;
        final status = r?.status ?? AccessRequestStatus.checking;
        final (IconData icon, Color color, String text) = switch (status) {
          AccessRequestStatus.pending => (
              Icons.hourglass_top_rounded,
              const Color(0xFFD08A1E),
              'طلبك اتبعت ✔\n${r!.targetLabel}\n${r.statusLabel}. أول ما يوافق الفصل هيظهر في «فصولي» وهيوصلك إشعار.'
            ),
          AccessRequestStatus.approved => (
              Icons.check_circle_rounded,
              const Color(0xFF548B2A),
              'تمام ✅ ليك صلاحية على:\n${r!.targetLabel}'
            ),
          AccessRequestStatus.already => (
              Icons.check_circle_rounded,
              const Color(0xFF548B2A),
              'إنت ليك صلاحية بالفعل على:\n${r!.targetLabel}'
            ),
          AccessRequestStatus.invalid => (
              Icons.error_outline_rounded,
              const Color(0xFFC94B55),
              r?.statusLabel ?? 'الكود ده مش موجود'
            ),
          AccessRequestStatus.rejected => (
              Icons.cancel_rounded,
              const Color(0xFFC94B55),
              'الطلب اترفض.'
            ),
          _ => (
              Icons.sync_rounded,
              const Color(0xFF7552C8),
              'بيتم التأكد من الكود...\n(لو فضلت كده كتير يبقى النت ضعيف أو السيرفر لسه ماتحدّثش)'
            ),
        };
        final done = status == AccessRequestStatus.approved || status == AccessRequestStatus.already;
        return Container(
          margin: EdgeInsets.only(top: 14.h),
          padding: EdgeInsets.all(14.r),
          decoration: BoxDecoration(
            color: AppColors.bg(Colors.white),
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(color: AppColors.line(color.withOpacity(.35))),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, color: AppColors.fg(color)),
              SizedBox(width: 10.w),
              Expanded(
                child: Text(text,
                    style: TextStyle(
                        fontSize: 13.sp, height: 1.6, fontWeight: FontWeight.w600, color: AppColors.fg(Colors.black87))),
              ),
            ]),
            if (done) ...[
              SizedBox(height: 10.h),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const SplashPage(autoOpen: false)),
                  (route) => false,
                ),
                icon: const Icon(Icons.meeting_room_rounded),
                label: const Text('افتح «فصولي»'),
              ),
            ],
          ]),
        );
      },
    );
  }

  bool _isHidden = true;

  void _toggleVisibility() {
    setState(() {
      _isHidden = !_isHidden;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: AppColors.bg(AuthColors.purple),
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: Colors.transparent,
        foregroundColor: AppColors.fg(Colors.white),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text('انضمام بالكود',
            style: TextStyle(
                fontSize: 20.sp,
                color: AppColors.fg(Colors.white),
                fontWeight: FontWeight.bold)),
      ),
      body: AuthBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(18.w, 16.h, 18.w, 24.h),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 440.w),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FadeSlideIn(
                      beginOffset: const Offset(0, -.15),
                      child: Column(children: [
                        const PopInBadge(icon: Icons.vpn_key_rounded, size: 36),
                        SizedBox(height: 14.h),
                        Text(
                          'انضم لفصلك',
                          style: TextStyle(
                            fontSize: 25.sp,
                            fontWeight: FontWeight.w900,
                            color: AppColors.fg(Colors.white),
                          ),
                        ),
                        SizedBox(height: 6.h),
                        Text(
                          'اكتب كود الفصل. الطلب هيروح لأمين الاجتماع، وأول ما يوافق الفصل هيظهر عندك.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.sp,
                            height: 1.6,
                            color: AppColors.fg(Colors.white.withOpacity(.9)),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ]),
                    ),
                    SizedBox(height: 20.h),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 150),
                      child: AuthCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              height: 130.h,
                              decoration: BoxDecoration(
                                color: AppColors.bg(const Color(0xFFF1ECFA)),
                                borderRadius: BorderRadius.circular(18.r),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(18.r),
                                child: KeepImageColors(child: Image.asset('assets/images/back.jpg',
                                    fit: BoxFit.cover)),
                              ),
                            ),
                            SizedBox(height: 18.h),
                            AuthField(
                              controller: classCodeController,
                              hint: 'كود الفصل (أو كود أمين الاجتماع)',
                              icon: Icons.key_rounded,
                              obscureText: _isHidden,
                              textAlign: TextAlign.center,
                              textDirection: TextDirection.ltr,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => showStudents(),
                              suffixIcon: IconButton(
                                onPressed: _toggleVisibility,
                                icon: Icon(
                                  _isHidden
                                      ? Icons.visibility_off_rounded
                                      : Icons.visibility_rounded,
                                  color: AppColors.fg(Colors.grey),
                                ),
                              ),
                            ),
                            SizedBox(height: 8.h),
                            Row(children: [
                              Icon(Icons.info_outline_rounded,
                                  size: 14.sp, color: AppColors.fg(Colors.black38)),
                              SizedBox(width: 6.w),
                              Expanded(
                                child: Text(
                                  'اطلب الكود من أمين الاجتماع. كود الأمين بيروح طلبه للأدمن.',
                                  style: TextStyle(
                                      fontSize: 11.sp, color: AppColors.fg(Colors.black45)),
                                ),
                              ),
                            ]),
                            SizedBox(height: 18.h),
                            AuthButton(
                              label: isLoading ? 'جارٍ الإرسال...' : 'ابعت طلب الانضمام',
                              icon: Icons.send_rounded,
                              loading: isLoading,
                              onPressed: showStudents,
                            ),
                          ],
                        ),
                      ),
                    ),
                    _requestStatus(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
