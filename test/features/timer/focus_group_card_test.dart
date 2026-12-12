import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:desky/core/localization/app_translation.dart';
import 'package:desky/data/models/group_member_model.dart';
import 'package:desky/data/models/group_model.dart';
import 'package:desky/data/models/user_model.dart';
import 'package:desky/data/repositories/auth_repository.dart';
import 'package:desky/data/repositories/group_repository.dart';
import 'package:desky/data/repositories/settings_repository.dart';
import 'package:desky/features/auth/auth_notifier.dart';
import 'package:desky/features/groups/group_detail_screen.dart';
import 'package:desky/features/settings/settings_notifier.dart';
import 'package:desky/features/timer/widgets/focus_group_card.dart';

class _FakeGroupRepository extends GroupRepository {
  _FakeGroupRepository(this.members);
  final List<GroupMemberModel> members;

  @override
  Future<List<GroupMemberModel>> fetchMembers(
    int groupId, {
    int countryId = 23,
    int version = 810041,
  }) async =>
      members;
}

const _group = GroupModel(
  id: 101,
  name: 'Crack BCS (52nd)',
  category: 'BCS',
  dailyGoalHours: 8,
  membersCount: 3,
  maxCapacity: 20,
  isPrivate: false,
  leaderName: 'Líder',
  leaderUserId: 1,
);

const _user = UserModel(
  id: 1,
  name: 'student',
  email: '',
  jwtToken: 'token',
  userGroups: [_group],
);

GroupMemberModel _member(
  int id,
  String name, {
  bool studying = true,
  int studyMs = 0,
}) {
  return GroupMemberModel(
    userId: id,
    name: name,
    studiconId: 0,
    isStudying: studying,
    studyMs: studyMs,
    hasCustomAvatar: false,
  );
}

Future<void> _pump(
  WidgetTester tester, {
  required bool sessionActive,
  GroupRepository? repo,
  UserModel user = _user,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        groupRepositoryProvider.overrideWithValue(
          repo ?? _FakeGroupRepository(const []),
        ),
        authStateProvider.overrideWith(
          (ref) => AuthNotifier(AuthRepository())..state = AuthState(user: user),
        ),
        appTranslationProvider.overrideWith(
          (ref) => AppTranslationNotifier(ref)
            ..state = const AppTranslation(languageCode: 'pt'),
        ),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: FocusGroupCard(sessionActive: sessionActive),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets('renders nothing without a joined group', (tester) async {
    await _pump(
      tester,
      sessionActive: true,
      user: const UserModel(id: 1, name: 'n', email: '', jwtToken: 't'),
    );

    expect(find.text('Crack BCS (52nd)'), findsNothing);
  });

  testWidgets('renders nothing when no session is active', (tester) async {
    await _pump(
      tester,
      sessionActive: false,
      repo: _FakeGroupRepository([
        _member(2, 'Aιια✨', studyMs: 37315000),
      ]),
    );

    expect(find.text('Crack BCS (52nd)'), findsNothing);
  });

  testWidgets('shows group name, studying count and member times',
      (tester) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await _pump(
      tester,
      sessionActive: true,
      repo: _FakeGroupRepository([
        _member(2, 'Aιια✨', studyMs: 37315000),
        _member(3, 'jhoran', studying: false, studyMs: 32563000),
        _member(4, 'Hatch Tag', studyMs: 28165000),
      ]),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Crack BCS (52nd)'), findsOneWidget);
    // Studying members only: Aιια✨ and Hatch Tag.
    expect(find.text('2 members studying'), findsOneWidget);
    // Today times render h:mm:ss like the phone grid.
    expect(find.text('10:21:55'), findsOneWidget);
    expect(find.text('9:02:43'), findsOneWidget);
    expect(find.text('7:49:25'), findsOneWidget);
    // Tapping the card opens the full group screen (features preserved).
    await tester.tap(find.text('Crack BCS (52nd)'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(GroupDetailScreen), findsOneWidget);
  });
}
