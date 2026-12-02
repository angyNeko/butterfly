// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:uuid/uuid.dart';

const Uuid _uuidGenerator = Uuid();

/// Generates a time-ordered UUIDv7 string for client-side primary keys.
String newUuidV7() => _uuidGenerator.v7();
