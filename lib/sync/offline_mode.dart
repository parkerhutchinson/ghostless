import 'package:flutter/foundation.dart';
import 'package:sync_engine/sync_engine.dart';

/// Offline mode (Settings › Data): while it's on, nothing reaches for the
/// network: the database and file storage stop syncing (and stop retrying
/// a connection) until it's turned off. Everything still works on this
/// Mac and syncs once it's off. Kept on this Mac (collection `ui`, never
/// synced).
class OfflineMode extends ValueNotifier<bool> {
  OfflineMode(this._store) : super(_store.get(_ui, _key)?['on'] == true);

  final LocalStore _store;
  static const _ui = 'ui', _key = 'offline';

  @override
  set value(bool on) {
    if (on == value) return;
    _store.put(_ui, _key, {'on': on});
    super.value = on;
  }
}
