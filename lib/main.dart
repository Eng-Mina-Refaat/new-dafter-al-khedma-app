import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/business_logic/Class_cubit/class_cubit.dart';
import 'package:absence_management/core/app_theme.dart';
import 'package:absence_management/core/app_update.dart';
import 'package:absence_management/presentation/screens/update/update_pages.dart';
import 'package:absence_management/core/appearance.dart';
import 'package:absence_management/core/push_service.dart';
import 'package:absence_management/business_logic/competition_cubit/competition_cubit.dart';
import 'package:absence_management/business_logic/student_cubit/student_cubit.dart';
import 'package:absence_management/business_logic/user_cubit/user_cubit.dart';
import 'package:absence_management/business_logic/user_cubit/user_state.dart';
import 'package:absence_management/presentation/screens/page1/login_page.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/data/repo/competition_repo.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:absence_management/data/repo/user_repo.dart';
import 'package:absence_management/presentation/screens/start_page/launch_page.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  // Firestore mobile persistence keeps cached documents and queues writes
  // while offline; queued attendance changes sync when connectivity returns.
  FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: true);
  // إشعارات الموبايل (بتظهر حتى والتطبيق مقفول)
  await PushService.instance.init();
  // الوضع الليلي وحجم الخط المحفوظين
  await AppearanceSettings.instance.load();

  runApp(MultiBlocProvider(
    providers: [
      BlocProvider<UserCubit>(
        create: (context) => UserCubit(UserRepo()),
      ),
      BlocProvider<ClassCubit>(
        create: (context) => ClassCubit(ClassRepository()),
      ),
      BlocProvider<StudentCubit>(
        create: (context) => StudentCubit(StudentRepository()),
      ),
      BlocProvider<CompetitionCubit>(
        create: (context) => CompetitionCubit(QuizRepository()),
      )
    ],
    child: const MyApp(),
  ));
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// لما الخادم يرجع للتطبيق (كان في الخلفية): نتأكد إن متابعة حسابه شغالة،
  /// علشان لو الأدمن أوقفه أو حذفه وهو برّه، يطلع برسالة أول ما يرجع.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<UserCubit>().monitorUserStatus();
      _checkRequiredUpdate();
    }
  }

  bool _updateScreenShown = false;

  /// لو الأدمن رفع «أقل نسخة مسموحة» والتطبيق مفتوح: نقفله على شاشة التحديث.
  Future<void> _checkRequiredUpdate() async {
    if (_updateScreenShown) return;
    final update = await AppUpdate.check();
    final release = update.release;
    if (update.need != UpdateNeed.required || release == null) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    _updateScreenShown = true;
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => UpdateRequiredPage(
            release: release, currentVersion: update.currentVersion),
      ),
      (route) => false,
    );
  }

  /// لو الأدمن أوقف الحساب أو حذفه والخادم جوه التطبيق:
  /// نرجعه لصفحة الدخول ونعرضله رسالة.
  void _kickOut(String title, String message) {
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final dialogContext = _navigatorKey.currentContext;
      if (dialogContext == null) return;
      showDialog<void>(
        context: dialogContext,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          icon: Icon(Icons.block_rounded, color: AppColors.fg(Colors.red), size: 36),
          title: Text(title, textAlign: TextAlign.center),
          content: Text(message, textAlign: TextAlign.center),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('حسنًا'),
            ),
          ],
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(360, 690),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (_, child) {
        return ListenableBuilder(
          listenable: AppearanceSettings.instance,
          builder: (context, _) => MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorKey: _navigatorKey,
          title: 'دفتر الخدمة',
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: AppearanceSettings.instance.darkMode
              ? ThemeMode.dark
              : ThemeMode.light,
          locale: const Locale('ar', 'EG'), // اللغة الافتراضية عربية
          supportedLocales: const [
            Locale('ar', 'EG'),
            Locale('en', 'US'),
          ],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) {
            return BlocListener<UserCubit, UserState>(
              listenWhen: (_, state) =>
                  state is UserSuspended ||
                  state is UserDeleted ||
                  state is UserSessionEnded,
              listener: (context, state) {
                if (state is UserSuspended) {
                  _kickOut('تم إيقاف حسابك',
                      'تم إيقاف حسابك بواسطة المسؤول عن التطبيق، ومش هتقدر تستخدم التطبيق لحد ما يتم تفعيله تاني.\nتواصل مع المسؤول عن التطبيق.');
                } else if (state is UserDeleted) {
                  _kickOut('تم حذف حسابك',
                      'تم حذف حسابك بواسطة المسؤول عن التطبيق.\nلو ده حصل بالغلط تواصل مع المسؤول عن التطبيق.');
                } else if (state is UserSessionEnded) {
                  _kickOut('تم تسجيل خروجك',
                      'حسابك اتوقف أو اتحذف بواسطة المسؤول عن التطبيق.\nتواصل مع المسؤول عن التطبيق.');
                }
              },
              child: Directionality(
                textDirection:
                    isArabic(context) ? TextDirection.rtl : TextDirection.ltr,
                // الوضع الليلي + حجم الخط (من زرار "المظهر")
                child: ListenableBuilder(
                  listenable: AppearanceSettings.instance,
                  builder: (context, _) => applyAppearance(context, child!),
                ),
              ),
            );
          },
          home: const LaunchPage(),
          ),
        );
      },
    );
  }

  /// دالة لمعرفة إذا كانت اللغة الحالية عربية أم لا
  bool isArabic(BuildContext context) {
    return Localizations.localeOf(context).languageCode == 'ar';
  }
}
