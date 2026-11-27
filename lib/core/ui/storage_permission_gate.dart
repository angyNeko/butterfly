import 'package:flutter/material.dart';

import '../config/app_storage.dart';
import '../database/sembast_service.dart';
import '../theme/app_theme.dart';

/// Makes sure the app can write to the public Documents folder, then opens the
/// database and hands it to [builder]. Until then it shows a small setup screen.
class StoragePermissionGate extends StatefulWidget {
  const StoragePermissionGate({super.key, required this.builder});

  final Widget Function(SembastService db) builder;

  @override
  State<StoragePermissionGate> createState() => _StoragePermissionGateState();
}

enum _GateStatus { checking, needsAccess, error }

class _StoragePermissionGateState extends State<StoragePermissionGate>
    with WidgetsBindingObserver {
  _GateStatus _status = _GateStatus.checking;
  Widget? _app;
  String? _error;
  String _location = 'Documents';
  String _appName = 'This app';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppStorage.displayLocation().then((value) {
      if (mounted) setState(() => _location = value);
    });
    AppStorage.appName().then((value) {
      if (mounted && value.isNotEmpty) setState(() => _appName = value);
    });
    _openIfAllowed();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The user may have granted access from Android's app settings directly.
    if (state == AppLifecycleState.resumed && _status == _GateStatus.needsAccess && !_busy) {
      _openIfAllowed();
    }
  }

  Future<void> _openIfAllowed() async {
    try {
      if (!await AppStorage.hasAccess()) {
        if (mounted) setState(() => _status = _GateStatus.needsAccess);
        return;
      }
      final db = await SembastService.create();
      if (mounted) setState(() => _app = widget.builder(db));
    } catch (e) {
      if (mounted) {
        setState(() {
          _status = _GateStatus.error;
          _error = e.toString();
        });
      }
    }
  }

  Future<void> _requestAccess() async {
    setState(() => _busy = true);
    try {
      final granted = await AppStorage.requestAccess();
      if (granted) {
        await _openIfAllowed();
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Storage access is still off. The app needs it to save your data.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = _app;
    if (app != null) return app;

    return MaterialApp(
      title: 'Butterfly',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      debugShowCheckedModeBanner: false,
      home: Builder(builder: (context) => Scaffold(body: SafeArea(child: _buildBody(context)))),
    );
  }

  Widget _buildBody(BuildContext context) {
    final theme = Theme.of(context);

    switch (_status) {
      case _GateStatus.checking:
        return const Center(child: CircularProgressIndicator());

      case _GateStatus.error:
        return _centered(
          icon: Icons.error_outline,
          title: 'Could not open your data',
          message: _error ?? 'Unknown error',
          action: FilledButton(
            onPressed: () {
              setState(() => _status = _GateStatus.checking);
              _openIfAllowed();
            },
            child: const Text('Try again'),
          ),
          theme: theme,
        );

      case _GateStatus.needsAccess:
        return _centered(
          icon: Icons.folder_open,
          title: 'Allow access to Documents',
          message: '$_appName saves your receipts and balances in $_location so you can see, '
              'copy and back them up from your file manager, and so they are kept if the '
              'app is reinstalled.\n\nOn the next screen, turn on "Allow access to manage all files".',
          action: FilledButton.icon(
            onPressed: _busy ? null : _requestAccess,
            icon: const Icon(Icons.lock_open),
            label: const Text('Grant access'),
          ),
          theme: theme,
        );
    }
  }

  Widget _centered({
    required IconData icon,
    required String title,
    required String message,
    required Widget action,
    required ThemeData theme,
  }) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: theme.colorScheme.primary),
            const SizedBox(height: 24),
            Text(title, style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Text(message, style: theme.textTheme.bodyMedium, textAlign: TextAlign.center),
            const SizedBox(height: 32),
            action,
          ],
        ),
      ),
    );
  }
}
