import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:sync_engine/sync_engine.dart';

import '../app_theme.dart';
import '../tasks/form_buttons.dart' show deleteButtonStyle;
import '../tasks/due_date.dart' show formatTime;
import 'app_schema.dart';
import 'compatibility.dart';
import 'offline_mode.dart';
import 'remote_config.dart';
import 'sync_service.dart';
import '../widgets/sliding_toggle.dart';
import '../widgets/selected_text.dart';
import '../widgets/watched.dart';

/// The Sync section of Settings: where the app syncs to (or that it's
/// local-only), with buttons to connect, sync now, change or disconnect.
class SyncSettingsSection extends StatelessWidget {
  const SyncSettingsSection({super.key, required this.sync});
  final SyncService sync;

  @override
  Widget build(BuildContext context) => switch (sync.offline) {
    // Offline mode on or off changes what it shows.
    final offline? => ValueListenableBuilder(
      valueListenable: offline,
      builder: (context, _, _) => _connection(),
    ),
    null => _connection(),
  };

  Widget _connection() => Watched<SyncConnection?>(
    watch: sync.watch,
    current: () => sync.current,
    builder: (context, connection) {
      // Offline mode: the database it'll sync with once that's off.
      final paused = connection == null && (sync.offline?.value ?? false)
          ? sync.pausedConnection
          : null;
      final muted = TextStyle(fontSize: 13, color: context.colors.mutedText);
      Widget outlined(String label, VoidCallback onPressed) => OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: context.colors.text,
          side: BorderSide(color: context.colors.formBorder),
          // One width for every button in the Sync and Files boxes.
          minimumSize: const Size(dataButtonWidth, 40),
        ),
        child: Text(label),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          // The title, with how syncing is going at the right.
          Row(
            // The icon at the far right.
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Sync',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  color: context.colors.text,
                ),
              ),
              if (paused != null)
                const Icon(Symbols.wifi_tethering_off, size: 18)
              else if (connection != null)
                StreamBuilder<SyncStatus>(
                  key: ObjectKey(connection),
                  stream: connection.controller.statusStream,
                  initialData: connection.controller.status,
                  builder: (context, snap) =>
                      Icon(_phaseIcon(snap.requireData.phase), size: 18),
                ),
            ],
          ),
          if (paused != null)
            PausedStatus('${paused.kind.label} · ${paused.description}')
          else if (connection == null)
            Text(
              'Local only: your data stays on this Mac. Connect a database '
              'to share projects and tasks with other Macs.',
              style: muted,
            )
          else
            _ConnectionStatus(connection: connection),
          // Offline mode: nothing to do until it's off.
          if (paused != null)
            ...[]
          else if (connection == null)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                outlined(
                  'Connect to a database…',
                  () => showConnectDialog(context, sync),
                ),
              ],
            )
          else
            // Sync now at the left; Change and Disconnect at the right
            // (wrapping under it when there isn't room).
            DataButtons(
              children: [
                outlined('Sync data now', connection.controller.syncNow),
                outlined('Change', () => showConnectDialog(context, sync)),
                // Red, like a delete button.
                FilledButton(
                  style: deleteButtonStyle().merge(
                    FilledButton.styleFrom(
                      minimumSize: const Size(dataButtonWidth, 40),
                    ),
                  ),
                  onPressed: sync.disconnect,
                  child: const Text('Disconnect'),
                ),
              ],
            ),
        ],
      );
    },
  );
}

/// Settings › Data's Offline mode box (above Sync and Files): Off / On.
class OfflineModeSection extends StatelessWidget {
  const OfflineModeSection({super.key, required this.offline});
  final OfflineMode offline;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: offline,
    builder: (context, on, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        // The title, with the switch right beside it (the app's sliding
        // toggle: no pill-shaped switches).
        Row(
          spacing: 12,
          children: [
            Text(
              'Offline mode',
              style: TextStyle(fontSize: 12, color: context.colors.text),
            ),
            SlidingToggle<bool>(
              segments: const [
                ToggleSegment(value: false, label: 'Off'),
                ToggleSegment(value: true, label: 'On'),
              ],
              selected: on,
              onChanged: (v) => offline.value = v,
            ),
          ],
        ),
      ],
    ),
  );
}

/// A connection offline mode has paused: what it is, and that it's
/// paused.
class PausedStatus extends StatelessWidget {
  const PausedStatus(this.name, {super.key});
  final String name;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 2,
    children: [
      Text(name, style: const TextStyle(fontSize: 13.5)),
      Text(
        'Paused: offline mode is on.',
        style: TextStyle(fontSize: 12.5, color: context.colors.mutedText),
      ),
    ],
  );
}

/// "Sanity · abc123 / production", and how syncing is going.
class _ConnectionStatus extends StatelessWidget {
  const _ConnectionStatus({required this.connection});
  final SyncConnection connection;

  @override
  Widget build(BuildContext context) {
    final config = connection.config;
    return StreamBuilder<SyncStatus>(
      key: ObjectKey(connection),
      stream: connection.controller.statusStream,
      initialData: connection.controller.status,
      builder: (context, snap) {
        final s = snap.requireData;
        final last = s.lastSyncedAt;
        final pending = s.pending > 0 ? ' · ${s.pending} waiting to send' : '';
        // Its icon is at the right of the section's title row ([_phaseIcon]).
        final status = switch (s.phase) {
          SyncPhase.syncing => 'Syncing…$pending',
          SyncPhase.offline =>
            'Can’t reach it right now. ${retrying(s.retryIn)}$pending',
          SyncPhase.idle =>
            last == null
                ? 'Connected$pending'
                : 'Synced at ${formatTime(last.hour * 60 + last.minute)}'
                      '$pending',
        };
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    '${config.kind.label} · ${config.description}',
                    style: const TextStyle(fontSize: 13.5),
                  ),
                  Text(
                    status,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: context.colors.mutedText,
                    ),
                  ),
                  if (s.phase == SyncPhase.offline && s.lastError != null)
                    Text(
                      '${s.lastError}',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.colors.mutedText,
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// How syncing is going, as an icon (right of the Sync title).
IconData _phaseIcon(SyncPhase phase) => switch (phase) {
  SyncPhase.syncing => Symbols.sync,
  SyncPhase.offline => Symbols.wifi_tethering_off,
  SyncPhase.idle => Symbols.wifi_tethering,
};

/// The width of every button in Settings › Data's Sync and Files boxes,
/// so they line up (wide enough for the longest, "Sync files now").
const dataButtonWidth = 150.0;

/// Settings › Data's buttons: the first at the left and the rest at the
/// right, in one row; with no room for that (a narrow window), they
/// wrap onto as many rows as they need instead of overflowing.
class DataButtons extends StatelessWidget {
  const DataButtons({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // A very narrow window (under 600px): one to a line, each the box's
      // full width.
      if (MediaQuery.sizeOf(context).width < 600) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: children,
        );
      }
      final oneRow =
          box.maxWidth >=
          children.length * dataButtonWidth + (children.length - 1) * 8;
      if (!oneRow) {
        return Wrap(spacing: 8, runSpacing: 8, children: children);
      }
      return Row(
        spacing: 8,
        children: [children.first, const Spacer(), ...children.skip(1)],
      );
    },
  );
}

/// Picks a database and checks it before connecting.
Future<void> showConnectDialog(BuildContext context, SyncService sync) =>
    showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _ConnectDialog(sync: sync),
    );

/// One field of the connection form.
typedef _Field = ({String key, String label, String initial, bool secret});

class _ConnectDialog extends StatefulWidget {
  const _ConnectDialog({required this.sync});
  final SyncService sync;

  @override
  State<_ConnectDialog> createState() => _ConnectDialogState();
}

class _ConnectDialogState extends State<_ConnectDialog> {
  late RemoteKind _kind = widget.sync.saved?.kind ?? RemoteKind.sanity;

  /// Every field typed so far, by kind and key, so switching kinds and
  /// back keeps what was typed.
  final _controllers = <String, TextEditingController>{};
  late bool _ssl = switch (widget.sync.saved) {
    PostgresConfig(:final ssl) => ssl,
    _ => true,
  };

  bool _checking = false;
  bool _connecting = false;
  CompatibilityReport? _report;

  /// The settings [_report] is for; editing them clears it.
  RemoteConfig? _checked;

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// The form's fields for [kind], prefilled from the saved settings.
  List<_Field> _fields(RemoteKind kind) {
    final saved = widget.sync.saved?.toJson() ?? const {};
    String initial(String key, [String fallback = '']) =>
        saved['kind'] == kind.name ? '${saved[key] ?? fallback}' : fallback;
    _Field f(
      String key,
      String label, {
      String fallback = '',
      bool secret = false,
    }) => (
      key: key,
      label: label,
      initial: initial(key, fallback),
      secret: secret,
    );
    return switch (kind) {
      RemoteKind.sanity => [
        f('projectId', 'Project ID'),
        f('dataset', 'Dataset', fallback: 'production'),
        f('token', 'API token (Editor access)', secret: true),
      ],
      RemoteKind.contentful => [
        f('spaceId', 'Space ID'),
        f('environment', 'Environment', fallback: 'master'),
        f('locale', 'Locale', fallback: 'en-US'),
        f('deliveryToken', 'Content Delivery API token', secret: true),
        f('managementToken', 'Content Management API token', secret: true),
      ],
      RemoteKind.postgres || RemoteKind.mysql => [
        f('host', 'Host'),
        f(
          'port',
          'Port',
          fallback: kind == RemoteKind.postgres ? '5432' : '3306',
        ),
        f('database', 'Database'),
        f('username', 'Username'),
        f('password', 'Password', secret: true),
      ],
    };
  }

  TextEditingController _controller(_Field field) => _controllers.putIfAbsent(
    '${_kind.name}.${field.key}',
    () => AppTextController(text: field.initial),
  );

  /// The settings as typed.
  RemoteConfig? get _config {
    final values = {
      'kind': _kind.name,
      for (final f in _fields(_kind)) f.key: _controller(f).text,
    };
    return RemoteConfig.fromJson({
      ...values,
      if (values['port'] case final String port) 'port': int.tryParse(port),
      'ssl': _ssl,
    });
  }

  Future<void> _check() async {
    final config = _config!;
    setState(() {
      _checking = true;
      _report = null;
    });
    final report = await widget.sync.check(config);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _report = report;
      _checked = config;
    });
  }

  Future<void> _connect() async {
    setState(() => _connecting = true);
    await widget.sync.connect(_checked!, _report!);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final config = _config;
    final missing = config?.missing;
    final report = _report;
    final noun = switch (_kind) {
      RemoteKind.sanity => 'document type',
      RemoteKind.contentful => 'content type',
      _ => 'table',
    };
    return AlertDialog(
      backgroundColor: context.colors.surface,
      shape: formShape,
      title: const Text('Connect to a database'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              SlidingToggle<RemoteKind>(
                segments: [
                  for (final k in RemoteKind.values)
                    ToggleSegment(value: k, label: k.label),
                ],
                selected: _kind,
                onChanged: (k) => setState(() {
                  _kind = k;
                  _report = null;
                }),
              ),
              Text(
                'The database needs a $noun for each of '
                '${appSchema.keys.map((c) => '“$c”').join(', ')}, with '
                'fields named like the app’s. Check connection tests that '
                'it fits before anything is synced.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: context.colors.mutedText,
                ),
              ),
              for (final f in _fields(_kind))
                TextField(
                  key: ValueKey('${_kind.name}.${f.key}'),
                  controller: _controller(f),
                  obscureText: f.secret,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: const TextStyle(fontSize: 13.5),
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: f.label,
                    labelStyle: TextStyle(color: context.colors.mutedText),
                    contentPadding: const EdgeInsets.all(12),
                    enabledBorder: context.colors.fieldBorder,
                    border: context.colors.fieldBorder,
                  ),
                  // Changed settings need checking again.
                  onChanged: (_) => setState(() => _report = null),
                ),
              if (_kind == RemoteKind.postgres)
                CheckboxListTile(
                  value: _ssl,
                  onChanged: (v) => setState(() {
                    _ssl = v ?? true;
                    _report = null;
                  }),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('Require an encrypted (SSL) connection'),
                ),
              Text(
                'These settings, passwords and tokens included, are kept on '
                'this Mac only.',
                style: TextStyle(fontSize: 12, color: context.colors.mutedText),
              ),
              if (_checking)
                const Row(
                  spacing: 10,
                  children: [
                    SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    Text('Checking the database…'),
                  ],
                )
              else if (report != null)
                _ReportView(report: report),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        OutlinedButton(
          onPressed: missing == null && !_checking && !_connecting
              ? _check
              : null,
          style: OutlinedButton.styleFrom(
            foregroundColor: context.colors.text,
            side: BorderSide(color: context.colors.formBorder),
          ),
          child: Text(
            missing == null ? 'Check connection' : 'Enter the $missing',
          ),
        ),
        FilledButton(
          onPressed: report != null && report.compatible && !_connecting
              ? _connect
              : null,
          child: const Text('Connect'),
        ),
      ],
    );
  }
}

/// The check's findings, grouped by collection.
class _ReportView extends StatelessWidget {
  const _ReportView({required this.report});
  final CompatibilityReport report;

  @override
  Widget build(BuildContext context) {
    final muted = context.colors.mutedText;
    final error = Colors.red.shade300;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: formRadius,
        border: Border.all(color: context.colors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text(
            report.compatible
                ? 'This database works with the app.'
                : 'This database doesn’t fit the app yet.',
            style: const TextStyle(fontWeight: FontWeight.w400),
          ),
          for (final r in report.results)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Icon(
                  switch (r.level) {
                    CheckLevel.passed => Symbols.check_circle,
                    CheckLevel.warning => Symbols.warning,
                    CheckLevel.error => Symbols.error,
                  },
                  size: 16,
                  color: r.level == CheckLevel.error ? error : null,
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      style: const TextStyle(fontSize: 12.5),
                      children: [
                        if (r.collection case final c?)
                          TextSpan(
                            text: '$c  ',
                            style: const TextStyle(fontWeight: FontWeight.w400),
                          ),
                        TextSpan(text: r.message),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          if (report.compatible)
            Text(
              'Connecting merges this Mac’s data with the database’s: '
              'records on either side are copied to the other, and the '
              'newer change wins where both changed.',
              style: TextStyle(fontSize: 12, color: muted),
            ),
        ],
      ),
    );
  }
}
