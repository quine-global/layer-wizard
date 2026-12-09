import 'package:flutter/material.dart';

import 'confirmation_marker.dart';
import 'confirmation_page.dart';
import 'history/history_service.dart';
import 'recipes/recipe.dart';
import 'wizard_page.dart';

/// `layer-wizard [FILE.qsi]`: with a file (what double-clicking a `.qsi`
/// runs, via the desktop entry's `%f`), the wizard opens on that recipe,
/// ready to install.
void main(List<String> args) {
  runApp(LayerWizardApp(openedFile: args.isEmpty ? null : args.first));
}

class LayerWizardApp extends StatelessWidget {
  final String? openedFile;

  const LayerWizardApp({super.key, this.openedFile});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Layer Wizard',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: _StartupRouter(openedFile: openedFile),
    );
  }
}

class _Startup {
  final PendingConfirmation? pending;
  final Recipe? openedRecipe;
  final String? openError;

  _Startup({this.pending, this.openedRecipe, this.openError});
}

/// Checks for a pending post-reboot confirmation before deciding which
/// screen to show first.
class _StartupRouter extends StatelessWidget {
  final String? openedFile;

  const _StartupRouter({this.openedFile});

  /// Reconciles our layer history against the live `rpm-ostree status`
  /// before anything else — catches rollbacks, reboots into our own
  /// installs, and any manual changes made outside the app — then checks
  /// for a pending post-reboot confirmation, and reads the opened file.
  Future<_Startup> _startup() async {
    await HistoryService.instance.reconcile();
    final pending = await ConfirmationMarker.read();
    final path = openedFile;
    if (path == null) return _Startup(pending: pending);
    try {
      return _Startup(pending: pending, openedRecipe: await loadRecipeFile(path));
    } catch (e) {
      return _Startup(pending: pending, openError: 'Couldn\'t open $path: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Startup>(
      future: _startup(),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final startup = snapshot.data!;
        // An install still waiting for its post-reboot "did this work?"
        // answer comes first, even over a newly opened file: stacking a
        // second layer on an unconfirmed one muddles what a rollback undoes.
        if (startup.pending != null) {
          return ConfirmationPage(pending: startup.pending!);
        }
        return WizardHomePage(
          openedRecipe: startup.openedRecipe,
          openedFile: startup.openedRecipe == null ? null : openedFile,
          openError: startup.openError,
        );
      },
    );
  }
}
