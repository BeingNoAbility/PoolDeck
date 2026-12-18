import 'dart:convert';

/// Reusable in-memory CRUD table handler for TrueNAS JSON-RPC namespaces
/// (`<prefix>.query`, `<prefix>.create`, `<prefix>.update`, `<prefix>.delete`).
class DemoCrudTable {
  DemoCrudTable({
    required this.prefix,
    required this.rows,
    this.nextId = 10,
    this.v27Only = false,
    this.deepCloneOnRead = false,
    this.filterFields = const <String>[],
    this.supportsLimit = false,
    this.createAlias,
    this.returnNullOnMissingUpdate = false,
    this.deleteResult = true,
    this.allowCreate = true,
    this.allowUpdate = true,
    this.allowDelete = true,
    this.validateCreate,
    this.onCreate,
    this.formatCreateResult,
    this.onUpdate,
    this.canDelete,
    this.onAfterDelete,
    this.customDelete,
    this.onQueryRow,
  });

  final String prefix;
  final List<Map<String, dynamic>> rows;
  int nextId;
  final bool v27Only;
  final bool deepCloneOnRead;
  final List<String> filterFields;
  final bool supportsLimit;
  final String? createAlias;
  final bool returnNullOnMissingUpdate;
  final dynamic deleteResult;
  final bool allowCreate;
  final bool allowUpdate;
  final bool allowDelete;
  final ({int code, String message})? Function(Map<String, dynamic> payload)?
      validateCreate;
  final Map<String, dynamic> Function(int id, Map<String, dynamic> payload)?
      onCreate;
  final dynamic Function(Map<String, dynamic> created)? formatCreateResult;
  final dynamic Function(Map<String, dynamic> row, Map<String, dynamic> patch)?
      onUpdate;
  final bool Function(Map<String, dynamic> row)? canDelete;
  final void Function(dynamic id)? onAfterDelete;
  final void Function(
    List<dynamic> params,
    void Function(dynamic result) replyOk,
    void Function(int code, String message) replyErr,
  )? customDelete;
  final Map<String, dynamic> Function(Map<String, dynamic> row)? onQueryRow;

  static List<Map<String, dynamic>> deepCloneList(
    List<Map<String, dynamic>> src,
  ) =>
      src
          .map((m) => jsonDecode(jsonEncode(m)) as Map<String, dynamic>)
          .toList();

  bool tryHandle(
    String method,
    List<dynamic> params, {
    required bool isV27OrNewer,
    required void Function(dynamic result) replyOk,
    required void Function(int code, String message) replyErr,
  }) {
    final isQuery = method == '$prefix.query';
    final isCreate = allowCreate &&
        (method == '$prefix.create' ||
            (createAlias != null && method == createAlias));
    final isUpdate = allowUpdate && method == '$prefix.update';
    final isDelete = allowDelete && method == '$prefix.delete';
    if (!isQuery && !isCreate && !isUpdate && !isDelete) return false;

    if (v27Only && !isV27OrNewer) {
      replyErr(-32601, 'Method "$method" does not exist');
      return true;
    }

    if (isQuery) {
      var list = deepCloneOnRead
          ? deepCloneList(rows)
          : List<Map<String, dynamic>>.from(rows);
      if (filterFields.isNotEmpty && params.isNotEmpty && params.first is List) {
        for (final f in params.first as List) {
          if (f is List &&
              f.length == 3 &&
              filterFields.contains(f[0]) &&
              f[1] == '=') {
            list = list.where((r) => r[f[0]] == f[2]).toList();
          }
        }
      }
      if (supportsLimit && params.length >= 2 && params[1] is Map) {
        final lim = ((params[1] as Map)['limit'] as num?)?.toInt();
        if (lim != null && lim > 0 && list.length > lim) {
          list = list.take(lim).toList();
        }
      }
      if (onQueryRow != null) {
        list = list.map(onQueryRow!).toList(growable: false);
      }
      replyOk(list);
      return true;
    }

    if (isCreate) {
      final payload = Map<String, dynamic>.from(params.first as Map);
      final err = validateCreate?.call(payload);
      if (err != null) {
        replyErr(err.code, err.message);
        return true;
      }
      final id = nextId++;
      final created = onCreate != null
          ? onCreate!(id, payload)
          : <String, dynamic>{'id': id, ...payload};
      rows.add(created);
      replyOk(
        formatCreateResult != null
            ? formatCreateResult!(created)
            : (deepCloneOnRead ? Map<String, dynamic>.from(created) : created),
      );
      return true;
    }

    if (isUpdate) {
      final targetId = (params.first as num).toInt();
      final patch = Map<String, dynamic>.from(params[1] as Map);
      dynamic updated;
      for (final row in rows) {
        if (row['id'] == targetId) {
          if (onUpdate != null) {
            updated = onUpdate!(row, patch);
          } else {
            row.addAll(patch);
            updated = deepCloneOnRead ? Map<String, dynamic>.from(row) : row;
          }
          break;
        }
      }
      replyOk(updated ?? (returnNullOnMissingUpdate ? null : true));
      return true;
    }

    // delete
    if (customDelete != null) {
      customDelete!(params, replyOk, replyErr);
      return true;
    }
    final rawId = params.isNotEmpty ? params.first : null;
    final targetId = rawId is num ? rawId.toInt() : rawId;
    rows.removeWhere(
      (r) => r['id'] == targetId && (canDelete?.call(r) ?? true),
    );
    onAfterDelete?.call(targetId);
    replyOk(deleteResult);
    return true;
  }
}

/// Reusable singleton config handler (`<prefix>.config` & `<prefix>.update`).
class DemoConfigSingleton {
  DemoConfigSingleton({
    required this.prefix,
    required this.read,
    required this.write,
    this.v27Only = false,
    this.onRead,
    this.validateUpdate,
    this.replaceOnUpdate = false,
  });

  final String prefix;
  final Map<String, dynamic> Function() read;
  final void Function(Map<String, dynamic> next) write;
  final bool v27Only;
  final Map<String, dynamic> Function(Map<String, dynamic> cfg)? onRead;
  final ({int code, String message})? Function(
    Map<String, dynamic> current,
    Map<String, dynamic> patch,
  )? validateUpdate;
  final bool replaceOnUpdate;

  bool tryHandle(
    String method,
    List<dynamic> params, {
    required bool isV27OrNewer,
    required void Function(dynamic result) replyOk,
    required void Function(int code, String message) replyErr,
  }) {
    final isConfig = method == '$prefix.config';
    final isUpdate = method == '$prefix.update';
    if (!isConfig && !isUpdate) return false;

    if (v27Only && !isV27OrNewer) {
      replyErr(-32601, 'Method "$method" does not exist');
      return true;
    }

    if (isConfig) {
      final copy = Map<String, dynamic>.from(read());
      replyOk(onRead != null ? onRead!(copy) : copy);
      return true;
    }

    final current = read();
    final patch = Map<String, dynamic>.from(params.first as Map);
    final err = validateUpdate?.call(current, patch);
    if (err != null) {
      replyErr(err.code, err.message);
      return true;
    }
    if (replaceOnUpdate) {
      write(patch);
    } else {
      current.addAll(patch);
    }
    final nextCopy = Map<String, dynamic>.from(read());
    replyOk(onRead != null ? onRead!(nextCopy) : nextCopy);
    return true;
  }
}
