import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/commands/command.dart';

void main() {
  test(
    'a running command does not begin again; its result and state are exposed',
    () async {
      final gate = Completer<void>();
      var runs = 0;
      final command = Command0<int>(() async {
        runs++;
        await gate.future;
        return const Result.ok(7);
      });
      final notices = <(bool, bool)>[];
      command.addListener(
        () => notices.add((command.running, command.completed)),
      );
      final first = command.execute();
      await command.execute();
      expect(runs, 1);
      expect(command.running, true);
      gate.complete();
      await first;
      expect(command.running, false);
      expect(command.completed, true);
      expect((command.result! as Ok<int>).value, 7);
      expect(notices, [(true, false), (false, true)]);
      command.clearResult();
      expect(command.result, isNull);
      expect(command.completed, false);
    },
  );

  test('a superseding command lets the newest execution win and drops the older result', () async {
    final gates = <Completer<void>>[];
    final command = Command1<String, String>((name) async {
      final gate = Completer<void>();
      gates.add(gate);
      await gate.future;
      return Result.ok(name);
    }, supersedes: true);
    final a = command.execute('a');
    final b = command.execute('b');
    expect(command.running, true);
    gates[1].complete();
    await b;
    expect(command.running, false);
    expect((command.result! as Ok<String>).value, 'b');
    gates[0].complete();
    await a;
    expect(
      (command.result! as Ok<String>).value,
      'b',
      reason: 'the older execution landed for nothing',
    );
    expect(command.running, false);
  });

  test(
    'cancel drops the execution in flight and reports not running at once',
    () async {
      final gate = Completer<void>();
      final command = Command0<int>(() async {
        await gate.future;
        return const Result.ok(1);
      });
      final run = command.execute();
      expect(command.running, true);
      command.cancel();
      expect(command.running, false);
      expect(command.result, isNull);
      gate.complete();
      await run;
      expect(
        command.result,
        isNull,
        reason: 'the cancelled execution left nothing',
      );
      expect(command.running, false);
    },
  );

  test('a throwing action leaves the command failed, with the message a FormatException carries', () async {
    final command = Command0<int>(
      () async => throw const FormatException('Not this one.'),
    );
    await command.execute();
    expect(command.running, false);
    expect(command.error, true);
    expect(command.message, 'Not this one.');
    final other = Command0<int>(() async => throw StateError('nope'));
    await other.execute();
    expect(other.error, true);
    expect(other.message, contains('nope'));
  });
}
