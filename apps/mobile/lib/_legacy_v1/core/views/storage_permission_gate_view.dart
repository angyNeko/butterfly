// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../controllers/storage_gate_controller.dart';
import '../database/sembast_service.dart';
import '../theme/app_theme.dart';

/// Presentation shell that observes [StorageGateController] and builds the app
/// once storage access is granted and the database is open.
class StoragePermissionGateView extends StatefulWidget {
  const StoragePermissionGateView({
    super.key,
    required this.builder,
    this.appName = 'Red Cracker',
  });

  final Widget Function(SembastService db) builder;
  final String appName;

  @override
  State<StoragePermissionGateView> createState() =>
      _StoragePermissionGateViewState();
}

class _StoragePermissionGateViewState extends State<StoragePermissionGateView>
    with WidgetsBindingObserver {
  final StorageGateController _controller = StorageGateController();
  Widget? _cachedApp;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_onControllerChanged);
    _controller.initialize();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final state = _controller.state;
    if (state.status == StorageGateStatus.ready &&
        state.db != null &&
        _cachedApp == null) {
      _cachedApp = widget.builder(state.db!);
    }
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final gate = _controller.state;
    if (state == AppLifecycleState.resumed &&
        gate.status == StorageGateStatus.needsAccess &&
        !gate.busy) {
      _controller.openIfAllowed();
    }
  }

  Future<void> _handleRequestAccess(BuildContext context) async {
    final granted = await _controller.requestAccess();
    if (!granted && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Storage access is still off. The app needs it to save your data.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = _cachedApp;
    if (app != null) return app;

    return MaterialApp(
      title: widget.appName,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      debugShowCheckedModeBanner: false,
      home: Builder(
        builder: (context) => Scaffold(
          body: SafeArea(child: _buildBody(context, _controller.state)),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, StorageGateState state) {
    final theme = Theme.of(context);

    switch (state.status) {
      case StorageGateStatus.checking:
      case StorageGateStatus.ready:
        return const Center(child: CircularProgressIndicator());

      case StorageGateStatus.error:
        return _CenteredMessage(
          icon: Icons.error_outline,
          title: 'Could not open your data',
          message: state.error ?? 'Unknown error',
          action: FilledButton(
            onPressed: _controller.retry,
            child: const Text('Try again'),
          ),
          theme: theme,
        );

      case StorageGateStatus.needsAccess:
        return _CenteredMessage(
          icon: Icons.folder_open,
          title: 'Allow access to Documents',
          message:
              '${state.appName} saves your receipts and balances in ${state.location} '
              'so you can see, copy and back them up from your file manager, and so '
              'they are kept if the app is reinstalled.\n\n'
              'On the next screen, turn on "Allow access to manage all files".',
          action: FilledButton.icon(
            onPressed: state.busy ? null : () => _handleRequestAccess(context),
            icon: const Icon(Icons.lock_open),
            label: const Text('Grant access'),
          ),
          theme: theme,
        );
    }
  }
}

class _CenteredMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget action;
  final ThemeData theme;

  const _CenteredMessage({
    required this.icon,
    required this.title,
    required this.message,
    required this.action,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: theme.colorScheme.primary),
            const SizedBox(height: 24),
            Text(
              title,
              style: theme.textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            action,
          ],
        ),
      ),
    );
  }
}
