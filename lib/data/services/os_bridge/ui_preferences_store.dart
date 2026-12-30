import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Dedicated persistence store for non-sensitive UI preferences (theme, locale,
/// workspace mode, refresh cadence, card fold states, dismissed hints, and
/// ignored audit keys).
///
/// Architectural invariant (AG-10):
/// - Non-sensitive UI state MUST live here — NEVER inside OS Keychain/Keystore.
/// - Cold startup performs ONE async JSON read instead of 14 sequential
///   hardware keychain IPC calls.
/// - High-frequency toggles (e.g., collapsible card expansion states) coalesce
///   through a 400ms debounced, serialized atomic file writer (`tmp -> rename`).
abstract interface class UiPreferencesStore {
  Future<Map<String, String>> loadAll();
  Future<String?> getString(String key);
  Future<void> setString(String key, String? value, {bool immediate = false});
  Future<void> removeKeysWithPrefix(String prefix);
  Future<void> flush();
  void dispose();
}

/// Local atomic JSON file implementation for production desktop & mobile runs.
class LocalFileUiPreferencesStore implements UiPreferencesStore {
  LocalFileUiPreferencesStore({
    Directory? directoryOverride,
    this.debounceDuration = const Duration(milliseconds: 400),
  }) : _dirOverride = directoryOverride;

  static const String _fileName = 'pooldeck_ui_prefs_v1.json';

  final Directory? _dirOverride;
  final Duration debounceDuration;

  Map<String, String>? _cache;
  Completer<void>? _loadCompleter;
  Timer? _debounceTimer;
  Future<void> _writeChain = Future<void>.value();
  bool _dirty = false;
  bool _disposed = false;
  int _tmpSeq = 0;

  Future<File> _resolveFile() async {
    final dir = _dirOverride ?? await getApplicationSupportDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return File('${dir.path}${Platform.pathSeparator}$_fileName');
  }

  Future<Map<String, String>> _ensureLoaded() async {
    if (_cache != null) return _cache!;
    final inFlight = _loadCompleter;
    if (inFlight != null) {
      await inFlight.future;
      return _cache ??= <String, String>{};
    }
    final completer = Completer<void>();
    _loadCompleter = completer;
    try {
      final loaded = <String, String>{};
      try {
        final file = await _resolveFile();
        if (await file.exists()) {
          final raw = await file.readAsString();
          if (raw.trim().isNotEmpty) {
            final decoded = jsonDecode(raw);
            if (decoded is Map) {
              for (final entry in decoded.entries) {
                if (entry.value != null) {
                  loaded[entry.key.toString()] = entry.value.toString();
                }
              }
            }
          }
        }
      } on FormatException catch (e) {
        developer.log(
          'Resetting corrupt local UI preferences file',
          name: 'UiPreferencesStore',
          error: e,
        );
      } on FileSystemException catch (e) {
        developer.log(
          'Falling back to in-memory UI preferences for this session',
          name: 'UiPreferencesStore',
          error: e,
        );
      }
      _cache = loaded;
      return loaded;
    } finally {
      if (identical(_loadCompleter, completer)) {
        _loadCompleter = null;
      }
      if (!completer.isCompleted) {
        completer.complete();
      }
    }
  }

  @override
  Future<Map<String, String>> loadAll() async {
    final map = await _ensureLoaded();
    return Map<String, String>.unmodifiable(map);
  }

  @override
  Future<String?> getString(String key) async {
    final map = await _ensureLoaded();
    return map[key];
  }

  @override
  Future<void> setString(
    String key,
    String? value, {
    bool immediate = false,
  }) async {
    final map = await _ensureLoaded();
    if (value == null || value.isEmpty) {
      if (!map.containsKey(key)) return;
      map.remove(key);
    } else {
      if (map[key] == value) return;
      map[key] = value;
    }
    _dirty = true;
    if (immediate || debounceDuration <= Duration.zero) {
      _debounceTimer?.cancel();
      _debounceTimer = null;
      await _enqueueWrite();
      return;
    }
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounceDuration, () {
      if (!_disposed) {
        unawaited(_enqueueWrite());
      }
    });
  }

  @override
  Future<void> removeKeysWithPrefix(String prefix) async {
    if (prefix.isEmpty) return;
    final map = await _ensureLoaded();
    final before = map.length;
    map.removeWhere((k, _) => k.startsWith(prefix));
    if (map.length != before) {
      _dirty = true;
      await _enqueueWrite();
    }
  }

  Future<void> _enqueueWrite() {
    final snapshot = Map<String, String>.from(_cache ?? const {});
    _dirty = false;
    _writeChain = _writeChain.then((_) => _writeAtomic(snapshot));
    return _writeChain;
  }

  Future<void> _writeAtomic(Map<String, String> snapshot) async {
    try {
      final file = await _resolveFile();
      final seq = ++_tmpSeq;
      final tmp = File(
        '${file.path}.tmp.${DateTime.now().microsecondsSinceEpoch}.$seq',
      );
      final encoded = jsonEncode(snapshot);
      await tmp.writeAsString(encoded, flush: true);
      await tmp.rename(file.path);
    } on FileSystemException catch (e) {
      developer.log(
        'Non-fatal UI preferences write failure',
        name: 'UiPreferencesStore',
        error: e,
      );
    }
  }

  @override
  Future<void> flush() async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    if (_dirty) {
      await _enqueueWrite();
    } else {
      await _writeChain;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;
  }
}

/// Deterministic in-memory UI preferences store for unit & widget tests.
class InMemoryUiPreferencesStore implements UiPreferencesStore {
  InMemoryUiPreferencesStore([Map<String, String>? initial]) {
    if (initial != null) {
      _data.addAll(initial);
    }
  }

  final Map<String, String> _data = <String, String>{};
  int writeCount = 0;

  @override
  Future<Map<String, String>> loadAll() async =>
      Map<String, String>.unmodifiable(_data);

  @override
  Future<String?> getString(String key) async => _data[key];

  @override
  Future<void> setString(
    String key,
    String? value, {
    bool immediate = false,
  }) async {
    writeCount++;
    if (value == null || value.isEmpty) {
      _data.remove(key);
    } else {
      _data[key] = value;
    }
  }

  @override
  Future<void> removeKeysWithPrefix(String prefix) async {
    if (prefix.isEmpty) return;
    _data.removeWhere((k, _) => k.startsWith(prefix));
  }

  @override
  Future<void> flush() async {}

  @override
  void dispose() {}
}
