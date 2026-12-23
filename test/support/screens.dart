import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/app/auth_controller.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/features/alarms/alarm_challenge.dart';
import 'package:lifeos/features/alarms/alarm_logic.dart';
import 'package:lifeos/features/alarms/alarm_ring_screen.dart';
import 'package:lifeos/features/alarms/alarms_screen.dart';
import 'package:lifeos/features/auth/auth_screens.dart';
import 'package:lifeos/features/vault/vault_screen.dart';
import 'package:lifeos/features/calendar/calendar_screens.dart';
import 'package:lifeos/features/education/education_screens.dart';
import 'package:lifeos/features/finance/finance_forms.dart';
import 'package:lifeos/features/finance/finance_screens.dart';
import 'package:lifeos/features/finance/reports_screen.dart';
import 'package:lifeos/features/focus/focus_screen.dart';
import 'package:lifeos/features/forms/quick_forms.dart';
import 'package:lifeos/features/habits/habits_screens.dart';
import 'package:lifeos/features/more/record_lists.dart';
import 'package:lifeos/features/notes/notes_screens.dart';
import 'package:lifeos/features/search/search_screen.dart';
import 'package:lifeos/features/settings/settings_screen.dart';
import 'package:lifeos/features/subscriptions/subscription_detail.dart';
import 'package:material_ui/material_ui.dart';

/// Every pushed screen, keyed by a sortable file name, for visual review.
Map<String, Widget> reviewScreens(AppState state, AuthController auth) => {
  '10_subscriptions': SubscriptionsListScreen(appState: state),
  '11_subscription_detail': SubscriptionDetailScreen(
    appState: state,
    subscriptionId: state.subscriptions.first.id,
  ),
  '12_goals': GoalsListScreen(appState: state),
  '13_people': PeopleListScreen(appState: state),
  '14_budgets': BudgetsScreen(appState: state),
  '15_debts': DebtsScreen(appState: state),
  '16_reports': ReportsScreen(appState: state),
  '17_education': EducationScreen(appState: state),
  '18_subject': SubjectDetailScreen(
    appState: state,
    subjectId: state.docs(Collections.subjects).first.id,
  ),
  '19_calendar': CalendarScreen(appState: state),
  '20_reminders': ReminderCenterScreen(appState: state),
  '21_habits': HabitsScreen(appState: state),
  '22_notes': NotesScreen(appState: state),
  '23_focus': FocusScreen(appState: state),
  '24_search': SearchScreen(appState: state),
  '25_settings': SettingsScreen(appState: state, auth: auth),
  '26_expense_form': FinanceEntryForm(
    appState: state,
    initialType: FinanceEntryType.expense,
  ),
  '27_task_form': TaskForm(appState: state),
  '28_transfer_form': TransferForm(appState: state),
  '29_auth': AuthScreen(auth: auth),
  '30_note_editor': NoteEditor(appState: state),
  '31_alarms': AlarmsScreen(appState: state),
  '32_alarm_form': AlarmForm(appState: state, device: null),
  '33_vault': VaultScreen(appState: state),
  '34_alarm_ring_math': AlarmRingScreen(
    alarm: _challengeAlarm(AlarmChallenge.math),
    onStopped: () async {},
  ),
  '35_alarm_form_math': AlarmForm(
    appState: state,
    device: null,
    alarm: _challengeAlarm(AlarmChallenge.math),
  ),
  '36_alarm_form_scan': AlarmForm(
    appState: state,
    device: null,
    alarm: _challengeAlarm(AlarmChallenge.scan),
  ),
  '37_alarm_ring_plain': AlarmRingScreen(
    alarm: _challengeAlarm(AlarmChallenge.none),
    onStopped: () async {},
  ),
};

Alarm _challengeAlarm(AlarmChallenge challenge) {
  final now = DateTime(2026, 12, 23);
  return Alarm(
    LifeDoc(
      id: 'review-alarm',
      collection: Collections.alarms,
      data: Alarm.toData(
        hour: 6,
        minute: 30,
        label: 'Gym',
        weekdays: const [1, 2, 3, 4, 5],
        challenge: challenge,
        mathDifficulty: MathDifficulty.hard,
        scanCode: challenge == AlarmChallenge.scan ? '5012345678900' : '',
        scanFormat: 'Barcode',
        scanPlace: 'Bathroom',
      ),
      createdAt: now,
      updatedAt: now,
    ),
  );
}
