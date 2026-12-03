import 'package:material_ui/material_ui.dart';
import 'package:sync_engine/sync_engine.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'app_theme.dart';
import 'sync/sync_service.dart';
import 'widgets/watched.dart';

/// Small icon next to Settings (at the bottom of the sidebar) while
/// local data hasn't reached the server (offline, syncing, waiting);
/// nothing once it's synced. Hover it for the details.
class SyncStatusIndicator extends StatelessWidget {
  const SyncStatusIndicator({super.key, required this.sync});

  /// The connection picked in Settings; local-only without one.
  final SyncService sync;

  @override
  Widget build(BuildContext context) => Watched<SyncConnection?>(
    watch: sync.watch,
    current: () => sync.current,
    builder: (context, connection) => switch (connection) {
      null when sync.offline?.value ?? false => const _Status(
        Symbols.wifi_tethering_off,
        'Offline mode',
      ),
      null => const _Status(Symbols.wifi_tethering_off, 'Local only'),
      final c => _connected(c.controller, c.config.kind.label),
    },
  );

  Widget _connected(SyncController sync, String name) {
    return StreamBuilder<SyncStatus>(
      // Keyed so a new connection gets a fresh subscription.
      key: ObjectKey(sync),
      stream: sync.statusStream,
      initialData: sync.status,
      builder: (context, snapshot) {
        final s = snapshot.requireData;
        final pending = s.pending > 0 ? ' · ${s.pending} pending' : '';
        return switch (s.phase) {
          SyncPhase.syncing => _Status(
            Symbols.sync,
            'Syncing with $name…$pending',
          ),
          SyncPhase.offline => _Status(
            Symbols.wifi_tethering_off,
            'Can’t reach $name$pending\n'
            '${retrying(s.retryIn)}\n${s.lastError}',
          ),
          // Synced: nothing to show.
          SyncPhase.idle when pending.isEmpty => const SizedBox.shrink(),
          SyncPhase.idle => _Status(Symbols.cloud_upload, 'Waiting$pending'),
        };
      },
    );
  }
}

/// Just the icon; [message] shows in a tooltip on hover.
class _Status extends StatelessWidget {
  const _Status(this.icon, this.message);
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: message,
    // Padding gives the pointer a slightly bigger target than the icon.
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Icon(icon, size: 16, color: context.colors.text),
    ),
  );
}
