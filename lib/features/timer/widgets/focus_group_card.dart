import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/localization/app_translation.dart';
import '../../../core/theme/theme_palette.dart';
import '../../../data/models/group_member_model.dart';
import '../../../data/models/group_model.dart';
import '../../../data/repositories/group_repository.dart';
import '../../auth/auth_notifier.dart';
import '../../groups/group_detail_screen.dart';
import '../../groups/widgets/member_live_timer.dart';
import '../../settings/settings_notifier.dart';

/// Phone-style live group card for the timer screen ("Home – Focus in
/// Progress"): while a session is active it shows the joined group, how many
/// members are studying and the members themselves with their study times,
/// mirroring the original app's second card.
///
/// Without a joined group the card renders nothing, so the timer screen is
/// unchanged for users who never joined one. Tapping it opens the full
/// [GroupDetailScreen]; the member grid is capped in height and scrolls so the
/// centred timer never shifts.
class FocusGroupCard extends ConsumerStatefulWidget {
  const FocusGroupCard({
    super.key,
    required this.sessionActive,
  });

  /// True while the timer runs or is paused, i.e. a session exists.
  final bool sessionActive;

  @override
  ConsumerState<FocusGroupCard> createState() => _FocusGroupCardState();
}

class _FocusGroupCardState extends ConsumerState<FocusGroupCard> {
  Timer? _pollTimer;
  List<GroupMemberModel> _members = const [];
  bool _loading = false;

  GroupModel? _joinedGroup(WidgetRef ref) {
    final user = ref.read(authStateProvider).user;
    if (user == null || user.userGroups.isEmpty) return null;
    return user.userGroups.first;
  }

  @override
  void initState() {
    super.initState();
    _syncPolling();
  }

  @override
  void didUpdateWidget(covariant FocusGroupCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sessionActive != widget.sessionActive) _syncPolling();
  }

  void _syncPolling() {
    if (widget.sessionActive && _pollTimer == null) {
      _loadMembers();
      _pollTimer = Timer.periodic(const Duration(seconds: 10), (_) {
        _loadMembers();
      });
    } else if (!widget.sessionActive && _pollTimer != null) {
      _pollTimer!.cancel();
      _pollTimer = null;
      if (mounted) setState(() => _members = const []);
    }
  }

  Future<void> _loadMembers() async {
    final group = _joinedGroup(ref);
    if (group == null || !mounted || _loading) return;
    final settingsCountry = ref.read(settingsNotifierProvider).selectedCountry.id;
    _loading = true;
    try {
      final members = await ref
          .read(groupRepositoryProvider)
          .fetchMembers(group.id,
              countryId: settingsCountry > 0
                  ? settingsCountry
                  : ApiConstants.defaultCountryId);
      if (!mounted) return;
      setState(() => _members = _sorted(members));
    } catch (_) {
      // Silent refresh: keep the last snapshot on transient failures, the
      // next 10 s poll retries.
    } finally {
      _loading = false;
    }
  }

  /// Studying first, then the rest; each group sorted by today's time, like
  /// the phone app's study-room grid.
  List<GroupMemberModel> _sorted(List<GroupMemberModel> members) {
    int rank(GroupMemberModel m) =>
        m.isStudying && !m.isPaused ? 0 : (m.isPaused ? 1 : 2);
    final list = [...members];
    list.sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : b.studyMs.compareTo(a.studyMs);
    });
    return list;
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _pollTimer = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Watch (not read) so joining or leaving a group while the timer screen
    // is open shows or hides the card without a restart.
    final user = ref.watch(authStateProvider).user;
    final group =
        (user != null && user.userGroups.isNotEmpty) ? user.userGroups.first : null;
    if (!widget.sessionActive || group == null) return const SizedBox.shrink();
    final t = ref.watch(appTranslationProvider);
    final palette = context.palette;
    final studyingCount = _members
        .where((m) => m.isStudying && !m.isPaused)
        .length;

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
        child: Material(
          color: palette.card,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () =>
                Navigator.of(context).push(MaterialPageRoute(
              builder: (context) => GroupDetailScreen(group: group),
            )),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            group.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(
                          text: '$studyingCount ',
                          style: TextStyle(
                            color: palette.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextSpan(
                          text: t.tr('studying_now',
                              fallback: 'members studying'),
                          style: TextStyle(color: palette.textSecondary),
                        ),
                      ]),
                      style: const TextStyle(fontSize: 14),
                    ),
                    const SizedBox(height: 10),
                    Flexible(
                      child: _members.isEmpty && _loading
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Center(
                                child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: palette.primary,
                                  ),
                                ),
                              ),
                            )
                          : SingleChildScrollView(
                              child: LayoutBuilder(builder: (context, box) {
                                final columns = box.maxWidth >= 560 ? 6 : 4;
                                return GridView.builder(
                                  shrinkWrap: true,
                                  physics:
                                      const NeverScrollableScrollPhysics(),
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: columns,
                                    childAspectRatio: 2.4,
                                  ),
                                  itemCount: _members.length,
                                  itemBuilder: (context, index) =>
                                      _buildMemberCell(
                                          _members[index], t, palette),
                                );
                              }),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMemberCell(
      GroupMemberModel member, AppTranslation t, DeskyThemePalette palette) {
    final color = member.isStudying && !member.isPaused
        ? palette.primary
        : palette.textMuted;
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            member.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 12.5,
              fontWeight: member.isStudying && !member.isPaused
                  ? FontWeight.w600
                  : FontWeight.w400,
            ),
          ),
          MemberLiveTimer(
            isStudying: member.isStudying,
            isPaused: member.isPaused,
            sessionStartedAt: member.sessionStartedAt,
            activePrefix: '',
            staticLabel: _formatMs(member.studyMs),
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 12,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  /// `h:mm:ss` like the phone grid; 0 when the API reports nothing.
  String _formatMs(int ms) {
    final totalSeconds = (ms / 1000).floor();
    final h = totalSeconds ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    final s = totalSeconds % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }
}
