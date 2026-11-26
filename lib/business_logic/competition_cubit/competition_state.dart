part of 'competition_cubit.dart';

sealed class CompetitionState extends Equatable {
  const CompetitionState();

  @override
  List<Object> get props => [];
}

final class CompetitionInitial extends CompetitionState {}

class CompetitionLoading extends CompetitionState {}

class CompetitionError extends CompetitionState {
  final String message;

  const CompetitionError(this.message);

  @override
  List<Object> get props => [message];
}

class CompetitionLoaded extends CompetitionState {
  final List<CompetitionModel> quizzes;

  const CompetitionLoaded(this.quizzes);

  @override
  List<Object> get props => [quizzes];
}

class CompetitionUpdated extends CompetitionState {}

class CompetitionDeleted extends CompetitionState {}
