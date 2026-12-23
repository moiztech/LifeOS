import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/core/database/app_database.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/utils/recurrence.dart';
import 'package:lifeos/features/education/education_logic.dart';
import 'package:lifeos/features/finance/finance_logic.dart';
import 'package:lifeos/features/focus/focus_logic.dart';
import 'package:lifeos/features/habits/habit_logic.dart';

LifeDoc doc(String collection, Map<String, Object?> data, {String? id}) =>
    LifeDoc(
      id: id ?? '${collection}_${data.hashCode}',
      collection: collection,
      data: data,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

void main() {
  group('recurrence', () {
    test('month-end anchor uses last valid day and keeps the anchor', () {
      final feb = addMonthsAnchored(DateTime(2027, 1, 31), 1, 31);
      expect(feb, DateTime(2027, 2, 28));
      expect(addMonthsAnchored(feb, 1, 31), DateTime(2027, 3, 31));
      expect(
        addMonthsAnchored(DateTime(2028, 1, 31), 1, 31),
        DateTime(2028, 2, 29),
      );
    });

    test('renewal advances by cycle and one-time does not repeat', () {
      final start = DateTime(2026, 12, 23);
      expect(advanceRenewal(start, 'monthly', 23), DateTime(2027, 1, 23));
      expect(advanceRenewal(start, 'weekly', 23), DateTime(2026, 12, 30));
      expect(advanceRenewal(start, 'quarterly', 23), DateTime(2027, 3, 23));
      expect(
        advanceRenewal(DateTime(2028, 2, 29), 'annual', 29),
        DateTime(2029, 2, 28),
      );
      expect(advanceRenewal(start, 'one-time', 23), isNull);
    });
  });

  group('attendance (spec 8.5)', () {
    Subject subject({int required = 75, bool excused = false}) => Subject(
      doc(
        'subjects',
        Subject.toData(
          name: 'Calculus',
          attendanceRequired: required,
          excusedCounts: excused,
        ),
        id: 'calc',
      ),
    );
    List<LifeDoc> sessions(Map<String, int> counts) => [
      for (final entry in counts.entries)
        for (var i = 0; i < entry.value; i++)
          doc('attendance', {
            'subjectId': 'calc',
            'status': entry.key,
          }, id: '${entry.key}$i'),
    ];

    test('24 of 30 at 75% is 80% and allows 2 more misses', () {
      final summary = summarizeAttendance(
        subject(),
        sessions({'attended': 24, 'absent': 6, 'cancelled': 3}),
      );
      expect(summary.eligible, 30);
      expect(summary.percent, 80);
      expect(summary.canMiss, 2);
      expect(summary.mustAttend, isNull);
    });

    test('below threshold reports attendances needed', () {
      final summary = summarizeAttendance(
        subject(),
        sessions({'attended': 6, 'absent': 4}),
      );
      // (6 + k) / (10 + k) >= 0.75  ->  k = 6
      expect(summary.mustAttend, 6);
    });

    test('100% requirement after an absence cannot be restored', () {
      final summary = summarizeAttendance(
        subject(required: 100),
        sessions({'attended': 5, 'absent': 1}),
      );
      expect(summary.mustAttend, -1);
    });

    test('no sessions means no percentage, not 0%', () {
      expect(summarizeAttendance(subject(), const []).percent, isNull);
    });

    test('excused absences follow the institution policy', () {
      final records = sessions({'attended': 8, 'excused': 2});
      expect(summarizeAttendance(subject(), records).percent, 100);
      expect(summarizeAttendance(subject(excused: true), records).percent, 80);
    });
  });

  group('marks and GPA (spec 8.6)', () {
    final assessments = [
      doc(
        'assessments',
        Assessment.toData(
          subjectId: 's1',
          title: 'Mid',
          category: 'Exam',
          earned: 40,
          max: 50,
          weight: 30,
        ),
      ),
      doc(
        'assessments',
        Assessment.toData(
          subjectId: 's1',
          title: 'Quiz',
          category: 'Quiz',
          earned: 9,
          max: 10,
          weight: 20,
        ),
      ),
      doc(
        'assessments',
        Assessment.toData(
          subjectId: 's1',
          title: 'Final',
          category: 'Exam',
          earned: null,
          max: 100,
          weight: 50,
        ),
      ),
    ];

    test('weighted standing and target-grade calculator', () {
      final result = subjectResult('s1', assessments);
      expect(result.earnedPoints, closeTo(42, 1e-9)); // 24 + 18
      expect(result.currentPercent, closeTo(84, 1e-9));
      expect(result.weightsComplete, isTrue);
      expect(result.isFinal, isFalse);
      expect(result.requiredAverageFor(85), closeTo(86, 1e-9));
      expect(result.requiredAverageFor(99)! > 100, isTrue); // infeasible
    });

    test('incomplete weights make the target unavailable', () {
      final partial = subjectResult('s1', assessments.take(2).toList());
      expect(partial.weightsComplete, isFalse);
      expect(partial.requiredAverageFor(80), isNull);
    });

    test('marks outside the permitted range are rejected', () {
      expect(
        () => Assessment.toData(
          subjectId: 's',
          title: 't',
          category: 'c',
          earned: 11,
          max: 10,
          weight: 10,
        ),
        throwsArgumentError,
      );
    });

    test('GPA uses user scale, credits, and excludes incomplete subjects', () {
      const scale = [
        GradeBoundary(85, 'A', 4),
        GradeBoundary(70, 'B', 3),
        GradeBoundary(0, 'F', 0),
      ];
      final s1 = Subject(
        doc('subjects', Subject.toData(name: 'A', credits: 3), id: 's1'),
      );
      final s2 = Subject(
        doc(
          'subjects',
          Subject.toData(name: 'B', credits: 2, officialPoints: 3),
          id: 's2',
        ),
      );
      final s3 = Subject(
        doc('subjects', Subject.toData(name: 'C', credits: 3), id: 's3'),
      );
      final graded = [
        ...assessments.take(2),
        doc(
          'assessments',
          Assessment.toData(
            subjectId: 's1',
            title: 'Final',
            category: 'Exam',
            earned: 90,
            max: 100,
            weight: 50,
          ),
        ),
      ];
      final gpa = estimateGpa([s1, s2, s3], graded, scale);
      // s1: 24 + 18 + 45 = 87% -> A (4.0) x 3; s2 official 3.0 x 2
      expect(gpa.gpa, closeTo((12 + 6) / 5, 1e-9));
      expect(gpa.excluded.map((s) => s.name), ['C']);
      expect(estimateGpa([s1], graded, const []).gpa, isNull);
    });
  });

  group('habits (spec 15.1)', () {
    test('rest days do not break streaks; today is not a miss yet', () {
      // Weekdays only, started Monday 2026-12-07.
      final habit = Habit(
        doc(
          'habits',
          Habit.toData(
            name: 'Read',
            weekdays: const [1, 2, 3, 4, 5],
            startDate: DateTime(2026, 12, 7),
          ),
          id: 'h',
        ),
      );
      final logs = [
        for (final day in [
          '2026-12-10',
          '2026-12-11',
          '2026-12-14',
          '2026-12-15',
        ])
          doc('habit_logs', {'habitId': 'h', 'day': day, 'value': 1}, id: day),
      ];
      // Wednesday 16 Dec, not yet logged: Thu, Fri, (weekend), Mon, Tue = 4.
      final stats = habitStats(habit, logs, DateTime(2026, 12, 16, 9));
      expect(stats.currentStreak, 4);
      expect(stats.longestStreak, 4);
      expect(stats.doneToday, isFalse);
      // Mon 7, Tue 8, Wed 9 missed; 4 of 7 completed scheduled days.
      expect(stats.consistency, closeTo(4 / 7, 1e-9));
    });

    test('count habits need the full target', () {
      final habit = Habit(
        doc(
          'habits',
          Habit.toData(
            name: 'Water',
            kind: HabitKind.count,
            target: 8,
            unit: 'glasses',
            startDate: DateTime(2026, 12, 16),
          ),
          id: 'w',
        ),
      );
      final logs = [
        doc('habit_logs', {
          'habitId': 'w',
          'day': '2026-12-16',
          'value': 5,
        }, id: 'a'),
        doc('habit_logs', {
          'habitId': 'w',
          'day': '2026-12-16',
          'value': 2,
        }, id: 'b'),
      ];
      final stats = habitStats(habit, logs, DateTime(2026, 12, 16, 20));
      expect(stats.todayValue, 7);
      expect(stats.doneToday, isFalse);
    });
  });

  group('focus (spec 17.1)', () {
    test('pauses are excluded and early stops credit actual time only', () {
      final t0 = DateTime(2026, 12, 23, 9);
      LifeDoc wrap(Map<String, Object?> data) =>
          doc('focus_sessions', data, id: 'f');
      var session = FocusSession(
        wrap(FocusSession.start(label: 'Study', now: t0, plannedMinutes: 25)),
      );
      session = FocusSession(
        wrap(session.pause(t0.add(const Duration(minutes: 10)))),
      );
      session = FocusSession(
        wrap(session.resume(t0.add(const Duration(minutes: 15)))),
      );
      expect(
        session.elapsed(t0.add(const Duration(minutes: 20))),
        const Duration(minutes: 15),
      );
      session = FocusSession(
        wrap(session.finish(t0.add(const Duration(minutes: 20)))),
      );
      expect(session.completedSeconds, 15 * 60);
      expect(session.completedPlan, isFalse);
    });

    test('manual sessions cannot overlap existing ones', () {
      final existing = FocusSession(
        doc(
          'focus_sessions',
          FocusSession.manualEntry(
            label: 'A',
            start: DateTime(2026, 12, 23, 9),
            duration: const Duration(hours: 1),
            existing: const [],
          ),
          id: 'x',
        ),
      );
      expect(
        () => FocusSession.manualEntry(
          label: 'B',
          start: DateTime(2026, 12, 23, 9, 30),
          duration: const Duration(minutes: 30),
          existing: [existing],
        ),
        throwsArgumentError,
      );
    });
  });

  group('finance', () {
    const cash = FinanceAccount(
      id: 'cash',
      name: 'Cash',
      type: 'cash',
      currency: 'PKR',
      openingMinor: 10000,
    );
    const bank = FinanceAccount(
      id: 'bank',
      name: 'Bank',
      type: 'bank',
      currency: 'PKR',
      openingMinor: 500000,
    );

    test('transfers move money without income or spending; debts settle', () {
      final transfers = [
        TransferRecord(
          id: 't',
          fromAccountId: 'bank',
          toAccountId: 'cash',
          amountMinor: 500000 ~/ 2,
          currency: 'PKR',
          occurredAt: DateTime(2026, 12, 1),
        ),
      ];
      final debts = [
        doc(
          'debts',
          Debt.toData(
            personName: 'Ali',
            direction: DebtDirection.lent,
            principalMinor: 20000,
            currency: 'PKR',
            accountId: 'cash',
            issuedAt: DateTime(2026, 12, 2),
            payments: [
              DebtPayment(amountMinor: 5000, at: DateTime(2026, 12, 5)),
            ],
          ),
        ),
      ];
      expect(
        computeAccountBalance(
          account: bank,
          entries: const [],
          transfers: transfers,
          debts: debts,
        ),
        250000,
      );
      // 10000 + 250000 - 20000 lent + 5000 repaid
      expect(
        computeAccountBalance(
          account: cash,
          entries: const [],
          transfers: transfers,
          debts: debts,
        ),
        245000,
      );
      final debt = Debt(debts.single);
      expect(debt.outstandingMinor, 15000);
      expect(
        () => debt.withPayment(
          DebtPayment(amountMinor: 20000, at: DateTime(2026, 12, 6)),
        ),
        throwsArgumentError,
      );
    });

    test('budgets count only purchases in the period and category', () {
      final entries = [
        FinanceEntry(
          id: '1',
          operationId: '1',
          type: FinanceEntryType.expense,
          amountMinor: 3000,
          currency: 'PKR',
          description: '',
          category: 'Food',
          accountId: 'cash',
          occurredAt: DateTime(2026, 12, 3),
        ),
        FinanceEntry(
          id: '2',
          operationId: '2',
          type: FinanceEntryType.expense,
          amountMinor: 5000,
          currency: 'PKR',
          description: '',
          category: 'Food',
          accountId: 'cash',
          occurredAt: DateTime(2026, 11, 30),
        ),
        FinanceEntry(
          id: '3',
          operationId: '3',
          type: FinanceEntryType.income,
          amountMinor: 9000,
          currency: 'PKR',
          description: '',
          category: 'Salary',
          accountId: 'cash',
          occurredAt: DateTime(2026, 12, 4),
        ),
        FinanceEntry(
          id: '4',
          operationId: '4',
          type: FinanceEntryType.expense,
          amountMinor: 1000,
          currency: 'PKR',
          description: '',
          category: 'Travel',
          accountId: 'cash',
          occurredAt: DateTime(2026, 12, 4),
        ),
      ];
      final food = Budget(
        doc(
          'budgets',
          Budget.toData(
            name: 'Food',
            category: 'Food',
            amountMinor: 4000,
            currency: 'PKR',
            period: BudgetPeriod.monthly,
          ),
        ),
      );
      final status = budgetStatus(food, entries, DateTime(2026, 12, 23));
      expect(status.spentMinor, 3000);
      expect(status.threshold, 75);
      expect(status.daysRemaining, 9);
      final overall = Budget(
        doc(
          'budgets',
          Budget.toData(
            name: 'All',
            category: null,
            amountMinor: 4000,
            currency: 'PKR',
            period: BudgetPeriod.monthly,
          ),
        ),
      );
      expect(
        budgetStatus(overall, entries, DateTime(2026, 12, 23)).threshold,
        100,
      );
      expect(
        spendingByCategory(
          entries,
          start: DateTime(2026, 12),
          end: DateTime(2027),
          currency: 'PKR',
        ),
        {'Food': 3000, 'Travel': 1000},
      );
    });
  });

  group('repository actions (memory)', () {
    test(
      'subscription payment is idempotent per occurrence and advances',
      () async {
        final repo = MemoryLifeOSRepository();
        await repo.initialize();
        await repo.addSubscription(
          serviceName: 'Discord',
          plan: 'Nitro',
          priceMinor: 200000,
          currency: 'PKR',
          nextRenewal: DateTime(2027, 1, 31),
          cycle: 'monthly',
        );
        final sub = (await repo.subscriptions()).single;
        final cash = (await repo.accounts()).single;
        expect(
          await repo.recordSubscriptionPayment(
            subscription: sub,
            amountMinor: 200000,
            accountId: cash.id,
            paidAt: DateTime(2027, 1, 31),
          ),
          isTrue,
        );
        // The same occurrence again (e.g. a double tap on a stale screen).
        expect(
          await repo.recordSubscriptionPayment(
            subscription: sub,
            amountMinor: 200000,
            accountId: cash.id,
            paidAt: DateTime(2027, 1, 31),
          ),
          isFalse,
        );
        expect(await repo.financeEntries(), hasLength(1));
        expect(
          (await repo.subscriptions()).single.nextRenewal,
          DateTime(2027, 2, 28),
        );
      },
    );

    test(
      'transfer fee is a linked expense removed with the transfer',
      () async {
        final repo = MemoryLifeOSRepository();
        await repo.initialize();
        await repo.addAccount(
          name: 'Bank',
          type: 'bank',
          currency: 'PKR',
          openingMinor: 0,
        );
        final accounts = await repo.accounts();
        await repo.addTransfer(
          fromAccountId: accounts[1].id,
          toAccountId: accounts[0].id,
          amountMinor: 500000,
          currency: 'PKR',
          occurredAt: DateTime(2026, 12, 1),
          feeMinor: 2500,
        );
        expect((await repo.financeEntries()).single.category, 'Fees');
        await repo.deleteTransfer((await repo.transfers()).single.id);
        expect(await repo.financeEntries(), isEmpty);
        expect(
          () => repo.addTransfer(
            fromAccountId: 'a',
            toAccountId: 'a',
            amountMinor: 1,
            currency: 'PKR',
            occurredAt: DateTime(2026),
          ),
          throwsArgumentError,
        );
      },
    );
  });
}
