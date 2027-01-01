import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:notify/core/preferences/app_preferences.dart';

/// Pola pengulangan untuk Tugas & Rapat Synchro.
enum SynchroRecurrence {
  none('none', 'Tidak berulang', ''),
  daily('daily', 'Harian', 'Harian'),
  weekly('weekly', 'Mingguan', 'Mingguan'),
  monthly('monthly', 'Bulanan', 'Bulanan');

  const SynchroRecurrence(this.value, this.label, this.shortLabel);

  final String value;
  final String label;
  final String shortLabel;

  bool get isRecurring => this != SynchroRecurrence.none;

  static SynchroRecurrence fromValue(String? raw) {
    if (raw == null || raw.isEmpty) return SynchroRecurrence.none;
    return values.firstWhere(
      (e) => e.value == raw,
      orElse: () => SynchroRecurrence.none,
    );
  }
}

/// Menghitung tanggal berikutnya untuk [baseDate] sesuai pola [rule],
/// termasuk penanganan akhir bulan (mis. 31 Jan -> 28/29 Feb).
DateTime computeNextRecurrenceDate(
  DateTime baseDate,
  SynchroRecurrence rule,
) {
  final local = baseDate.toLocal();
  switch (rule) {
    case SynchroRecurrence.none:
      return local;
    case SynchroRecurrence.daily:
      return DateTime(
        local.year,
        local.month,
        local.day + 1,
        local.hour,
        local.minute,
        local.second,
      );
    case SynchroRecurrence.weekly:
      return DateTime(
        local.year,
        local.month,
        local.day + 7,
        local.hour,
        local.minute,
        local.second,
      );
    case SynchroRecurrence.monthly:
      final nextMonthFirst = DateTime(local.year, local.month + 1, 1);
      final daysInNextMonth =
          DateTime(nextMonthFirst.year, nextMonthFirst.month + 1, 0).day;
      final clampedDay =
          local.day > daysInNextMonth ? daysInNextMonth : local.day;
      return DateTime(
        nextMonthFirst.year,
        nextMonthFirst.month,
        clampedDay,
        local.hour,
        local.minute,
        local.second,
      );
  }
}

/// Menghasilkan deret tanggal pengulangan sejumlah [count] (termasuk [startDate]).
List<DateTime> generateRecurrenceSeries(
  DateTime startDate,
  SynchroRecurrence rule, {
  int count = 4,
}) {
  final safeCount = count.clamp(1, 24);
  if (!rule.isRecurring || safeCount == 1) {
    return [startDate.toLocal()];
  }
  final dates = <DateTime>[startDate.toLocal()];
  var current = startDate.toLocal();
  for (var i = 1; i < safeCount; i++) {
    current = computeNextRecurrenceDate(current, rule);
    dates.add(current);
  }
  return dates;
}

/// Persistensi aturan pengulangan per Task (`task:<id>`) dan Meeting (`meeting:<id>`).
class SynchroRecurrenceRulesNotifier
    extends Notifier<Map<String, SynchroRecurrence>> {
  static const String _key = 'notify_synchro_recurrence_rules_v1';
  bool _updatedByUser = false;

  static String taskKey(String taskId) => 'task:$taskId';
  static String meetingKey(String meetingId) => 'meeting:$meetingId';

  @override
  Map<String, SynchroRecurrence> build() {
    _updatedByUser = false;
    unawaited(_load());
    return const {};
  }

  Future<void> _load() async {
    final raw = await ref.read(preferencesGatewayProvider).getString(_key);
    if (!ref.mounted || _updatedByUser || raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final next = <String, SynchroRecurrence>{};
        for (final entry in decoded.entries) {
          final parsed = SynchroRecurrence.fromValue(entry.value?.toString());
          if (parsed.isRecurring) {
            next[entry.key.toString()] = parsed;
          }
        }
        state = Map.unmodifiable(next);
      }
    } catch (_) {}
  }

  Future<void> _save(Map<String, SynchroRecurrence> next) async {
    _updatedByUser = true;
    state = Map.unmodifiable(next);
    final encoded = <String, String>{
      for (final entry in next.entries)
        if (entry.value.isRecurring) entry.key: entry.value.value,
    };
    await ref
        .read(preferencesGatewayProvider)
        .setString(_key, jsonEncode(encoded));
  }

  SynchroRecurrence ruleForTask(String taskId) =>
      state[taskKey(taskId)] ?? SynchroRecurrence.none;

  SynchroRecurrence ruleForMeeting(String meetingId) =>
      state[meetingKey(meetingId)] ?? SynchroRecurrence.none;

  Future<void> setTaskRule(String taskId, SynchroRecurrence rule) async {
    if (ruleForTask(taskId) == rule) return;
    final next = Map<String, SynchroRecurrence>.from(state);
    if (rule.isRecurring) {
      next[taskKey(taskId)] = rule;
    } else {
      next.remove(taskKey(taskId));
    }
    await _save(next);
  }

  Future<void> setMeetingRule(String meetingId, SynchroRecurrence rule) async {
    if (ruleForMeeting(meetingId) == rule) return;
    final next = Map<String, SynchroRecurrence>.from(state);
    if (rule.isRecurring) {
      next[meetingKey(meetingId)] = rule;
    } else {
      next.remove(meetingKey(meetingId));
    }
    await _save(next);
  }

  Future<void> removeTaskRule(String taskId) =>
      setTaskRule(taskId, SynchroRecurrence.none);

  Future<void> removeMeetingRule(String meetingId) =>
      setMeetingRule(meetingId, SynchroRecurrence.none);
}

final synchroRecurrenceRulesProvider = NotifierProvider<
    SynchroRecurrenceRulesNotifier, Map<String, SynchroRecurrence>>(
  SynchroRecurrenceRulesNotifier.new,
);
