// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../controllers/people_controller.dart';
import '../../models/person_model.dart';

class AddPersonDialog extends ConsumerStatefulWidget {
  final Person? personToEdit;

  const AddPersonDialog({super.key, this.personToEdit});

  @override
  ConsumerState<AddPersonDialog> createState() => _AddPersonDialogState();
}

class _AddPersonDialogState extends ConsumerState<AddPersonDialog> {
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.personToEdit?.name ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    final controller = ref.read(peopleControllerProvider.notifier);
    if (widget.personToEdit != null) {
      await controller.renamePerson(widget.personToEdit!, name);
    } else {
      await controller.addPerson(name);
    }

    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.personToEdit != null;

    return AlertDialog(
      title: Text(isEditing ? 'Edit Person' : 'Add Person'),
      content: TextField(
        controller: _nameController,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
          labelText: 'Name',
          hintText: "Enter person's name",
          border: OutlineInputBorder(),
          prefixIcon: Icon(Icons.person_outline),
        ),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(isEditing ? 'Update' : 'Save'),
        ),
      ],
    );
  }
}
