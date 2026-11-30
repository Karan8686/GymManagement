import 'package:flutter/foundation.dart';

/// Representation of operational failures with typed error details.
@immutable
class Failure {
  final String message;
  final String? code;
  final Object? originalException;

  const Failure({
    required this.message,
    this.code,
    this.originalException,
  });

  @override
  String toString() => 'Failure(message: $message, code: $code)';
}

/// Generic Result type to handle Success and Error states cleanly without raw exceptions.
@immutable
abstract class Result<T> {
  const Result();

  const factory Result.success(T data) = Success<T>;
  const factory Result.failure(Failure failure) = Error<T>;

  bool get isSuccess => this is Success<T>;
  bool get isFailure => this is Error<T>;

  T? get dataOrNull => isSuccess ? (this as Success<T>).data : null;
  Failure? get failureOrNull => isFailure ? (this as Error<T>).failure : null;

  R when<R>({
    required R Function(T data) success,
    required R Function(Failure failure) failure,
  }) {
    if (this is Success<T>) {
      return success((this as Success<T>).data);
    } else {
      return failure((this as Error<T>).failure);
    }
  }
}

@immutable
class Success<T> extends Result<T> {
  final T data;
  const Success(this.data);
}

@immutable
class Error<T> extends Result<T> {
  final Failure failure;
  const Error(this.failure);
}
