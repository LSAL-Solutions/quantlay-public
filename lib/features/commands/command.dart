import 'package:flutter/foundation.dart';

/// What an action came to: its value, or the error it threw.
sealed class Result<T> {
  const Result();
  const factory Result.ok(T value) = Ok<T>;
  const factory Result.failure(Object error) = Failure<T>;
}

final class Ok<T> extends Result<T> {
  const Ok(this.value);
  final T value;
}

final class Failure<T> extends Result<T> {
  const Failure(this.error);
  final Object error;
}

typedef CommandAction0<T> = Future<Result<T>> Function();
typedef CommandAction1<T, A> = Future<Result<T>> Function(A argument);

/// An action a view model exposes to its view, with the state the view
/// shows while it runs and after: running, done, or failed, and the result.
///
/// The view listens to the command, not the model, for that state. A
/// command that is running does not begin again on a second ask, unless it
/// [supersedes]: then the newest execution wins, and an older one still in
/// flight drops its result on landing. An action reads [ticket] before its
/// first await and asks [isCurrent] after each, so it never touches state
/// on behalf of an execution the model has moved past.
abstract class Command<T> extends ChangeNotifier {
  Command({this.supersedes = false});

  /// Whether a new execution replaces one still running.
  final bool supersedes;

  bool _running = false;

  /// The action is executing.
  bool get running => _running;

  Result<T>? _result;

  /// The last execution's outcome, or null while running or after
  /// [clearResult].
  Result<T>? get result => _result;

  /// The last execution failed.
  bool get error => _result is Failure<T>;

  /// The last execution completed with a value.
  bool get completed => _result is Ok<T>;

  /// The failure's message, where the error carries one: the text a view
  /// can show beside a retry.
  String? get message => switch (_result) {
    Failure<T>(:final error) => switch (error) {
      FormatException(:final message) => message,
      _ => error.toString(),
    },
    _ => null,
  };

  int _ticket = 0;

  /// The execution now running; an action keeps it for [isCurrent].
  int get ticket => _ticket;

  /// Whether [ticket] is still the execution the command waits on.
  bool isCurrent(int ticket) => ticket == _ticket;

  /// Forgets the last result, so a view that acted on an error does not
  /// act on it again.
  void clearResult() {
    _result = null;
    notifyListeners();
  }

  /// Ends the execution in flight with nothing: the subject moved under it.
  /// [running] is false at once; the execution's result is dropped.
  void cancel() {
    if (!_running) return;
    ++_ticket;
    _running = false;
    _result = null;
    notifyListeners();
  }

  Future<void> _execute(CommandAction0<T> action) async {
    if (_running && !supersedes) return;
    final ticket = ++_ticket;
    _running = true;
    _result = null;
    notifyListeners();
    try {
      final value = await action();
      if (ticket != _ticket) return;
      _result = value;
    } catch (error) {
      if (ticket != _ticket) return;
      _result = Failure<T>(error);
    } finally {
      if (ticket == _ticket) {
        _running = false;
        notifyListeners();
      }
    }
  }
}

/// A [Command] whose action takes no argument.
final class Command0<T> extends Command<T> {
  Command0(this._action, {super.supersedes});
  final CommandAction0<T> _action;
  Future<void> execute() => _execute(_action);
}

/// A [Command] whose action takes one argument.
final class Command1<T, A> extends Command<T> {
  Command1(this._action, {super.supersedes});
  final CommandAction1<T, A> _action;
  Future<void> execute(A argument) => _execute(() => _action(argument));
}
