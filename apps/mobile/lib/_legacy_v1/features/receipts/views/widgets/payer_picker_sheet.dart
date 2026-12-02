// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/avatar_colors.dart';
import '../../../people/controllers/people_controller.dart';
import '../../../people/models/person_model.dart';

/// Opens a bottom sheet to choose who paid for a receipt (defaults to "Me").
/// Returns the selected `personId`, or `null` if dismissed.
Future<String?> showPayerPickerSheet(
  BuildContext context, {
  required String selectedPersonId,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => _PayerPickerSheet(selectedPersonId: selectedPersonId),
  );
}

class _PayerPickerSheet extends ConsumerWidget {
  final String selectedPersonId;

  const _PayerPickerSheet({required this.selectedPersonId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final peopleAsync = ref.watch(activePeopleProvider);
    final theme = Theme.of(context);

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.65,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              'Who Paid This Receipt?',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'If someone else paid, your tagged items will count as "You owe" them.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            const Divider(),
            Flexible(
              child: peopleAsync.when(
                loading: () => const SizedBox(
                  height: 140,
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Error: $e'),
                ),
                data: (people) => ListView(
                  shrinkWrap: true,
                  children: [
                    for (final person in people)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: person.isSelf
                              ? theme.colorScheme.primary
                              : avatarColorForName(person.name),
                          child: person.isSelf
                              ? const Icon(
                                  Icons.person,
                                  color: Colors.white,
                                  size: 20,
                                )
                              : Text(
                                  person.name.isNotEmpty
                                      ? person.name[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                        title: Text(
                          person.isSelf ? 'Me (I paid)' : person.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: person.isSelf
                            ? const Text('Others tagged on items owe you')
                            : Text(
                                'Your items on this receipt are owed to ${person.name}',
                              ),
                        trailing: selectedPersonId == person.personId
                            ? Icon(
                                Icons.check_circle,
                                color: theme.colorScheme.primary,
                              )
                            : null,
                        onTap: () => Navigator.pop(context, person.personId),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Helper to resolve a readable payer label from a [peopleMap].
String payerDisplayName(String paidByPersonId, Map<String, Person> peopleMap) {
  if (paidByPersonId == Person.selfId) return 'Me';
  return peopleMap[paidByPersonId]?.name ?? 'Someone';
}
