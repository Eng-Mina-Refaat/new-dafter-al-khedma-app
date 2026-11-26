part of 'student_cubit.dart';

abstract class StudentState {}

class StudentInitial extends StudentState {}

class StudentLoading extends StudentState {}

class StudentAttendanceUpdated extends StudentState {}

class StudentLoaded extends StudentState {
  final List<StudentModel> students;

  StudentLoaded({required this.students});
}

class StudentError extends StudentState {
  final String message;

  StudentError({required this.message});
}
