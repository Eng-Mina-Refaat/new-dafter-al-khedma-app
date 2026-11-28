import 'package:absence_management/data/models/user_model.dart';
import 'package:equatable/equatable.dart';

// ✅ الحالة الأساسية
abstract class UserState extends Equatable {
  @override
  List<Object?> get props => [];
}

// ✅ الحالة الابتدائية (Initial)
class UserInitial extends UserState {}

// ✅ حالة التحميل (Loading)
class UserLoading extends UserState {}

// ✅ حالة النجاح مع رسالة مخصصة (Success)
class UserSuccess extends UserState {
  final String message;

  UserSuccess(this.message);

  @override
  List<Object?> get props => [message];
}

// ✅ حالة الخطأ مع رسالة مخصصة (Error)
class UserError extends UserState {
  final String errorMessage;

  UserError(this.errorMessage);

  @override
  List<Object?> get props => [errorMessage];
}

// ✅ حالة تحميل المستخدمين (Loaded)
class UserLoaded extends UserState {
  final List<UserModel> users;

  UserLoaded(this.users);

  @override
  List<Object?> get props => [users];
}

// ✅ حالة تسجيل الدخول (UserLoggedIn)
class UserLoggedIn extends UserState {
  final UserModel user;

  UserLoggedIn(this.user);

  @override
  List<Object?> get props => [user];
}

class UserDeleted extends UserState {}

/// الأدمن أوقف/رفض حساب الخادم وهو جوه التطبيق.
class UserSuspended extends UserState {}

class UserLoggedOut extends UserState {}

/// جلسة الخادم اتقفلت من السيرفر (الحساب اتوقف أو اتحذف من Authentication)
/// من غير ما هو يعمل تسجيل خروج.
class UserSessionEnded extends UserState {}

class UserLoginFailed extends UserState {
  final String error;

  UserLoginFailed(this.error);

  @override
  List<Object?> get props => [error];
}
