import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../schedule_close_notifier.dart';

/// Sleep timer dialog: pick a duration (preset chips or custom minutes) after
/// which the app closes itself cleanly — timer synced, PC left on. When a
/// schedule is already active it shows the live countdown with reschedule and
/// cancel options.
class ScheduleCloseDialog extends ConsumerStatefulWidget {
  const ScheduleCloseDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const ScheduleCloseDialog(),
    );
  }

  @override
  ConsumerState<ScheduleCloseDialog> createState() => _ScheduleCloseDialogState();
}

class _ScheduleCloseDialogState extends ConsumerState<ScheduleCloseDialog> {
  final _minutesController = TextEditingController();
  int? _selectedPresetMinutes;

  static const List<int> _presets = [15, 30, 45, 60];

  @override
  void dispose() {
    _minutesController.dispose();
    super.dispose();
  }

  int? _parseCustomMinutes() {
    final raw = _minutesController.text.trim();
    if (raw.isEmpty) return null;
    final value = int.tryParse(raw);
    if (value == null || value < 1 || value > 24 * 60) return null;
    return value;
  }

  @override
  Widget build(BuildContext context) {
    final scheduleState = ref.watch(scheduleCloseNotifierProvider);
    final notifier = ref.read(scheduleCloseNotifierProvider.notifier);
    final scheduled = scheduleState.isScheduled;

    return AlertDialog(
      title: const Text('Schedule app close'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (scheduled) ...[
            Text(
              _formatRemaining(scheduleState.remainingSeconds ?? 0),
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'The app will close and your session will sync.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 16),
          ],
          const Text('Close the app in:'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: _presets.map((minutes) {
              final selected = _selectedPresetMinutes == minutes;
              return ChoiceChip(
                label: Text('$minutes min'),
                selected: selected,
                onSelected: (_) {
                  setState(() {
                    _selectedPresetMinutes = minutes;
                    _minutesController.clear();
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _minutesController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Custom minutes',
              hintText: 'e.g. 50',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() => _selectedPresetMinutes = null),
          ),
        ],
      ),
      actions: [
        if (scheduled)
          TextButton(
            onPressed: () {
              notifier.cancel();
              Navigator.pop(context);
            },
            child: const Text('Cancel schedule'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        TextButton(
          onPressed: () {
            final minutes = _selectedPresetMinutes ?? _parseCustomMinutes();
            if (minutes == null) return;
            notifier.schedule(Duration(minutes: minutes));
            Navigator.pop(context);
          },
          child: Text(scheduled ? 'Reschedule' : 'Schedule'),
        ),
      ],
    );
  }

  String _formatRemaining(int totalSeconds) {
    final h = totalSeconds ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    final s = totalSeconds % 60;
    if (h > 0) {
      return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}
