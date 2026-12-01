// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

class Person {
  /// Fixed id of the built-in "Me" person (the app's user).
  /// See docs/self-tagging-and-finance-tracker.md.
  static const String selfId = 'self';

  String personId;
  String name;
  bool active;

  /// True only for the built-in "Me" person. Items (or shares of items) tagged to
  /// Me are the user's own spending and are excluded from the collection pool.
  bool isSelf;

  Person({
    required this.personId,
    required this.name,
    this.active = true,
    this.isSelf = false,
  });

  // Convert object to Map for Sembast
  Map<String, dynamic> toMap() {
    return {
      'personId': personId,
      'name': name,
      'active': active,
      'isSelf': isSelf,
    };
  }

  // Convert Map back to Person object
  factory Person.fromMap(Map<String, dynamic> map) {
    return Person(
      personId: map['personId'] as String,
      name: map['name'] as String,
      // Older records may lack these fields
      active: map['active'] as bool? ?? true,
      isSelf: map['isSelf'] as bool? ?? false,
    );
  }
}
