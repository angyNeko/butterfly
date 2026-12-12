// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

/// Ratcheting architectural guard: prevents `packages/ui/**` from adding new
/// direct reads of `*RepositoryProvider` instead of delegating to `packages/core`
/// use-case actions.
///
/// Rules enforced:
/// 1. Any file NOT in [_legacyAllowlist] must have 0 `*RepositoryProvider`
///    references (locking in all migrated and new UI files).
/// 2. Any file IN [_legacyAllowlist] must not exceed its recorded count.
/// 3. If a file in [_legacyAllowlist] drops below its recorded count (or reaches
///    0), the script fails with a reminder to tighten/remove that entry so the
///    allowlist monotonically shrinks to empty.
const Map<String, int> _legacyAllowlist = {
  'packages/ui/compact/lib/home/compact_dashboard_view.dart': 1,
  'packages/ui/compact/lib/manage/compact_notifications_screen.dart': 4,
  'packages/ui/compact/lib/manage/compact_settings_screens.dart': 18,
  'packages/ui/compact/lib/manage/compact_wallet_qr_screen.dart': 3,
  'packages/ui/compact/lib/manage/manage_sections.dart': 12,
  'packages/ui/compact/lib/payslips/payroll_profile_sheet.dart': 3,
  'packages/ui/compact/lib/payslips/payslip_sheets.dart': 3,
  'packages/ui/compact/lib/people/collection_receipt_share_sheet.dart': 2,
  'packages/ui/compact/lib/people/compact_people_view.dart': 1,
  'packages/ui/compact/lib/schedules/compact_schedules_view.dart': 6,
  'packages/ui/wide/lib/home/wide_dashboard_view.dart': 1,
  'packages/ui/wide/lib/manage/wide_manage_hub.dart': 17,
  'packages/ui/wide/lib/manage/wide_wallet_qr_pane.dart': 3,
  'packages/ui/wide/lib/payslips/wide_payslips_view.dart': 3,
  'packages/ui/wide/lib/people/wide_collection_receipt_dialog.dart': 2,
  'packages/ui/wide/lib/people/wide_people_view.dart': 1,
  'packages/ui/wide/lib/schedules/wide_schedules_view.dart': 6,
  'packages/ui/wide/lib/shell.dart': 1,
};

final _repoProviderPattern = RegExp(r'\b\w*RepositoryProvider\b');

void main() {
  final uiDir = Directory('packages/ui');
  if (!uiDir.existsSync()) {
    stderr.writeln(
      'ERROR: Run this script from the repository root (missing packages/ui).',
    );
    exitCode = 2;
    return;
  }

  final violations = <String>[];
  final ratchetReminders = <String>[];
  final seenCounts = <String, int>{};

  final dartFiles = uiDir
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .where((f) => !f.path.replaceAll('\\', '/').contains('/.dart_tool/'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  for (final file in dartFiles) {
    final rel = file.path.replaceAll('\\', '/');
    final lines = file.readAsLinesSync();
    final matchedLines = <int>[];

    for (var i = 0; i < lines.length; i++) {
      final trimmed = lines[i].trimLeft();
      if (trimmed.startsWith('//')) continue;
      final matches = _repoProviderPattern.allMatches(lines[i]);
      for (final _ in matches) {
        matchedLines.add(i + 1);
      }
    }

    if (matchedLines.isNotEmpty) {
      seenCounts[rel] = matchedLines.length;
    }

    final allowed = _legacyAllowlist[rel];
    if (allowed == null) {
      if (matchedLines.isNotEmpty) {
        violations.add(
          'DISALLOWED: $rel has ${matchedLines.length} *RepositoryProvider '
          'reference(s) at line(s) ${matchedLines.join(', ')}. '
          'Delegate through a packages/core/lib/usecases/* action provider instead.',
        );
      }
    } else if (matchedLines.length > allowed) {
      violations.add(
        'REGRESSION: $rel grew from $allowed to ${matchedLines.length} '
        '*RepositoryProvider reference(s) (lines: ${matchedLines.join(', ')}).',
      );
    } else if (matchedLines.length < allowed) {
      ratchetReminders.add(
        'RATCHET: $rel dropped from $allowed to ${matchedLines.length} '
        '*RepositoryProvider reference(s). Update _legacyAllowlist in '
        'tool/check_ui_repo_guard.dart${matchedLines.isEmpty ? ' (remove entry)' : ''}.',
      );
    }
  }

  for (final entry in _legacyAllowlist.entries) {
    if (!File(entry.key).existsSync()) {
      ratchetReminders.add(
        'RATCHET: ${entry.key} no longer exists. Remove it from _legacyAllowlist.',
      );
    }
  }

  if (violations.isNotEmpty || ratchetReminders.isNotEmpty) {
    for (final v in violations) {
      stderr.writeln(v);
    }
    for (final r in ratchetReminders) {
      stderr.writeln(r);
    }
    exitCode = 1;
    return;
  }

  final totalRemaining = seenCounts.values.fold<int>(0, (s, n) => s + n);
  stdout.writeln(
    'UI repository guard passed '
    '(${dartFiles.length} UI Dart files checked; '
    '$totalRemaining legacy reference(s) across ${seenCounts.length} allowlisted file(s)).',
  );
}
