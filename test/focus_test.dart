import 'package:codename/focus/focus_session.dart';
import 'package:codename/tasks/task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sync_engine/sync_engine.dart';

void main() {
  test('clear takes every task off', () {
    final s = const FocusSession().add('a').add('b');
    expect(s.clear().taskIds, isEmpty);
    expect(s.clear().minutes, s.minutes);
  });

  test('+ and − step to multiples of five', () {
    expect([1, 4, 5, 7, 10, 178, 180].map(FocusSession.stepUp), [
      5,
      5,
      10,
      10,
      15,
      180,
      180,
    ]);
    expect([180, 12, 10, 6, 5, 3, 2].map(FocusSession.stepDown), [
      175,
      10,
      5,
      5,
      1,
      1,
      1,
    ]);
  });

  final t0 = DateTime.utc(2026, 11, 29, 9);
  Duration mins(int m) => Duration(minutes: m);

  group('FocusSession timer', () {
    test('starts with the whole length, stopped', () {
      const s = FocusSession(minutes: 25);
      expect(s.running, isFalse);
      expect(s.paused, isFalse);
      expect(s.remaining(t0), mins(25));
      expect(s.progress(t0), 0);
    });

    test('counts down while running, never below zero', () {
      final s = const FocusSession(minutes: 25).start(t0);
      expect(s.running, isTrue);
      expect(s.remaining(t0.add(mins(10))), mins(15));
      expect(s.progress(t0.add(mins(10))), closeTo(0.4, 1e-9));
      expect(s.remaining(t0.add(mins(30))), Duration.zero);
      expect(s.finished(t0.add(mins(25))), isTrue);
      expect(s.finished(t0.add(mins(24))), isFalse);
    });

    test('pausing keeps what is left; starting again carries on', () {
      final paused = const FocusSession(minutes: 25)
          .start(t0)
          .pause(t0.add(mins(5)));
      expect(paused.paused, isTrue);
      // Time passing while paused changes nothing.
      expect(paused.remaining(t0.add(mins(60))), mins(20));
      final again = paused.start(t0.add(mins(60)));
      expect(again.remaining(t0.add(mins(70))), mins(10));
    });

    test('starting once it ran out starts over', () {
      final done = const FocusSession(minutes: 15).start(t0);
      final later = t0.add(mins(20));
      expect(done.start(later).remaining(later), mins(15));
    });

    test('reset and a new length stop it, from the start', () {
      final running = const FocusSession(minutes: 25).start(t0);
      expect(running.reset().running, isFalse);
      expect(running.reset().remaining(t0.add(mins(5))), mins(25));
      final changed = running.withMinutes(45);
      expect(changed.running, isFalse);
      expect(changed.remaining(t0), mins(45));
      expect(const FocusSession().withMinutes(0).minutes, 1);
      expect(const FocusSession().withMinutes(999).minutes, 180);
    });
  });

  group('FocusSession notify and repeat', () {
    test('notify on and repeat off to start; kept through changes', () {
      const s = FocusSession();
      expect(s.notify, isTrue);
      expect(s.repeat, isFalse);
      final set = s.withNotify(false).withRepeat(true);
      expect(set.withMinutes(45).notify, isFalse);
      expect(set.withMinutes(45).repeat, isTrue);
      expect(set.start(t0).reset().repeat, isTrue);
      final back = FocusSession.fromJson(set.toJson());
      expect(back.notify, isFalse);
      expect(back.repeat, isTrue);
    });

    test('rollOver starts the next round once it runs out', () {
      final s = const FocusSession(minutes: 25).withRepeat(true).start(t0);
      // Not yet out: as it is.
      expect(s.rollOver(t0.add(mins(10))).endsAt, s.endsAt);
      // Just out: a round on, counting from the last end.
      final next = s.rollOver(t0.add(mins(26)));
      expect(next.endsAt, t0.add(mins(50)));
      expect(next.remaining(t0.add(mins(26))), mins(24));
      // Several rounds gone by (the app was closed): caught up.
      expect(s.rollOver(t0.add(mins(80))).endsAt, t0.add(mins(100)));
    });

    test('rollOver leaves it alone without repeat, or when stopped', () {
      final once = const FocusSession(minutes: 25).start(t0);
      expect(once.rollOver(t0.add(mins(30))).endsAt, once.endsAt);
      final paused = const FocusSession(minutes: 25)
          .withRepeat(true)
          .start(t0)
          .pause(t0.add(mins(5)));
      expect(paused.rollOver(t0.add(mins(60))).paused, isTrue);
    });
  });

  group('FocusSession editing', () {
    test('edit pauses it, keeping the time, through changes', () {
      final editing = const FocusSession(minutes: 25)
          .start(t0)
          .edit(t0.add(mins(10)));
      expect(editing.editing, isTrue);
      expect(editing.running, isFalse);
      expect(editing.remaining(t0.add(mins(60))), mins(15));
      // A new length or option: the paused time stays.
      final changed = editing.withMinutes(45).withRepeat(true);
      expect(changed.editing, isTrue);
      expect(changed.remaining(t0), mins(15));
      expect(FocusSession.fromJson(changed.toJson()).editing, isTrue);
    });

    test('start out of editing begins afresh with the new length', () {
      final later = t0.add(mins(30));
      final s = const FocusSession(minutes: 25)
          .start(t0)
          .edit(t0.add(mins(10)))
          .withMinutes(45)
          .start(later);
      expect(s.editing, isFalse);
      expect(s.running, isTrue);
      expect(s.remaining(later), mins(45));
    });

    test('editing once it has run out keeps nothing', () {
      final s = const FocusSession(minutes: 25)
          .start(t0)
          .edit(t0.add(mins(30)));
      expect(s.editing, isFalse);
      expect(s.paused, isFalse);
      expect(const FocusSession().edit(t0).editing, isFalse);
    });
  });

  group('FocusSession tasks', () {
    test('add, remove and move keep the order', () {
      var s = const FocusSession().add('a').add('b').add('c').add('a');
      expect(s.taskIds, ['a', 'b', 'c']);
      s = s.move('c', 0);
      expect(s.taskIds, ['c', 'a', 'b']);
      s = s.remove('a');
      expect(s.taskIds, ['c', 'b']);
      expect(s.keepOnly(['b']).taskIds, ['b']);
    });

    test('round-trips through JSON, running or paused', () {
      final running = const FocusSession(minutes: 45).add('a').start(t0);
      final back = FocusSession.fromJson(running.toJson());
      expect(back.taskIds, ['a']);
      expect(back.minutes, 45);
      expect(back.endsAt, running.endsAt);
      final paused = running.pause(t0.add(mins(5)));
      expect(FocusSession.fromJson(paused.toJson()).left, mins(40));
      expect(FocusSession.fromJson(null).minutes, 25);
    });
  });

  test('focusCandidates: assigned, open, not picked; soonest due first', () {
    Task task(
      String id, {
      String? who = 'me',
      DateTime? due,
      bool done = false,
    }) {
      final t = Task(
        id: id,
        title: id,
        status: 'todo',
        originId: 'p',
        projectIds: const ['p'],
        assigneeId: who,
        dueDate: due,
        createdAt: t0,
      );
      return done ? t.withCompleted('p', true) : t;
    }

    final tasks = [
      task('zeta'),
      task('late', due: DateTime(2026, 12, 9)),
      task('soon', due: DateTime(2026, 12, 1)),
      task('theirs', who: 'other'),
      task('done', done: true),
      task('alpha'),
      task('picked'),
    ];
    expect(
      [
        for (final t in focusCandidates(
          tasks,
          profileId: 'me',
          picked: ['picked'],
        ))
          t.id,
      ],
      ['soon', 'late', 'alpha', 'zeta'],
    );
    expect(focusCandidates(tasks, profileId: null), isEmpty);
  });

  test('formatCountdown', () {
    expect(formatCountdown(mins(25)), '25:00');
    expect(formatCountdown(const Duration(minutes: 4, seconds: 5)), '4:05');
    expect(formatCountdown(const Duration(milliseconds: 1)), '0:01');
    expect(formatCountdown(Duration.zero), '0:00');
    expect(formatCountdown(const Duration(hours: 1)), '1:00:00');
  });

  test('FocusRepository keeps each profile\'s session', () async {
    final repo = FocusRepository(LocalStore.inMemory());
    repo.update('me', (s) => s.add('a').withMinutes(45));
    expect(repo.of('me').taskIds, ['a']);
    expect(repo.of('me').minutes, 45);
    expect(repo.of('you').taskIds, isEmpty);
    expect(await repo.watch('me').first, isA<FocusSession>());
  });
}
