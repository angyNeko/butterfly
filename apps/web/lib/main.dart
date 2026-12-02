// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() {
  runApp(const ProviderScope(child: ButterflyWebBootstrapApp()));
}

class ButterflyWebBootstrapApp extends StatelessWidget {
  const ButterflyWebBootstrapApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Butterfly Web (Workspace Bootstrap)',
      theme: ThemeData.dark(useMaterial3: true),
      home: const Scaffold(
        body: Center(
          child: Text('Butterfly Web — Phase 0 Workspace Ready'),
        ),
      ),
    );
  }
}
