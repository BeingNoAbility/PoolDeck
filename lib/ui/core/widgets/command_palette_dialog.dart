import 'dart:async';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/global_activity_center_sheet.dart';
import 'package:pooldeck/ui/core/widgets/pool_capacity_bays_card.dart';
import 'package:pooldeck/ui/ops/ops_ui_helpers.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/connection_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/network_and_automation_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/system_ops_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/virtualization_view_model.dart';
import 'package:provider/provider.dart';

part 'command_palette_items_builder.dart';

enum _CommandGroup { assets, actions, navigation }

class _CommandItem {
  const _CommandItem({
    required this.id,
    required this.group,
    required this.title,
    required this.subtitle,
    required this.keywords,
    required this.icon,
    required this.route,
    this.requiresProMode = false,
    this.actionId,
    this.customExecute,
  });

  final String id;
  final _CommandGroup group;
  final String title;
  final String subtitle;
  final String keywords;
  final IconData icon;
  final String route;
  final bool requiresProMode;
  final String? actionId;
  final Future<void> Function(BuildContext rootContext)? customExecute;

  bool matches(String query) {
    if (query.isEmpty) return true;
    final q = query.toLowerCase();
    return title.toLowerCase().contains(q) ||
        subtitle.toLowerCase().contains(q) ||
        keywords.toLowerCase().contains(q);
  }
}

/// Global Command, Live Asset Search & Quick-Ops Palette (`Ctrl/⌘ + K`).
class PoolDeckCommandPalette extends StatefulWidget {
  const PoolDeckCommandPalette({
    super.key,
    this.onTriggerAction,
  });

  final ValueChanged<String>? onTriggerAction;

  static Future<void> show(
    BuildContext context, {
    ValueChanged<String>? onTriggerAction,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => PoolDeckCommandPalette(onTriggerAction: onTriggerAction),
    );
  }

  @override
  State<PoolDeckCommandPalette> createState() => _PoolDeckCommandPaletteState();
}

class _PoolDeckCommandPaletteState extends State<PoolDeckCommandPalette> {
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _inputFocusNode = FocusNode();
  String _query = '';
  int _selectedIndex = 0;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  void _execute(_CommandItem item, BuildContext rootContext) {
    final prefs = context.read<AppPreferencesViewModel>();
    Navigator.of(context).pop();
    if (item.actionId == 'toggle_workspace_mode') {
      prefs.toggleWorkspaceMode();
      return;
    }
    if (item.customExecute != null) {
      unawaited(item.customExecute!(rootContext));
      return;
    }
    if (item.actionId != null) {
      widget.onTriggerAction?.call(item.actionId!);
      return;
    }
    if (item.route.isNotEmpty) {
      rootContext.go(item.route);
    }
  }

  void _moveSelection(
    int delta,
    int count,
    List<({String? header, _CommandItem? item, int flatIndex})> rows,
  ) {
    if (count <= 0) return;
    final nextIndex = (_selectedIndex + delta + count) % count;
    setState(() {
      _selectedIndex = nextIndex;
    });
    if (_scrollCtrl.hasClients) {
      var targetY = 0.0;
      for (final r in rows) {
        if (r.flatIndex == nextIndex) break;
        targetY += r.header != null ? 30.0 : 58.0;
      }
      final viewport = _scrollCtrl.position.viewportDimension;
      final current = _scrollCtrl.offset;
      if (targetY < current + 24.0 || targetY + 58.0 > current + viewport - 12.0) {
        final clamped = (targetY - viewport * 0.35).clamp(
          0.0,
          _scrollCtrl.position.maxScrollExtent,
        );
        _scrollCtrl.animateTo(
          clamped,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    final rootContext = Navigator.of(context).context;

    final allItems = _buildAllItems(context, l10n);
    final matched =
        allItems.where((it) => it.matches(_query)).toList(growable: false);

    final assets = matched
        .where((i) => i.group == _CommandGroup.assets)
        .take(_query.isEmpty ? 4 : 30)
        .toList(growable: false);
    final actions = matched
        .where((i) => i.group == _CommandGroup.actions)
        .toList(growable: false);
    final navs = matched
        .where((i) => i.group == _CommandGroup.navigation)
        .toList(growable: false);

    final orderedItems = <_CommandItem>[...assets, ...actions, ...navs];
    final effectiveSelected = orderedItems.isEmpty
        ? 0
        : _selectedIndex.clamp(0, orderedItems.length - 1);

    final rows = <({String? header, _CommandItem? item, int flatIndex})>[];
    var flatIdx = 0;
    void appendSection(String header, List<_CommandItem> section) {
      if (section.isEmpty) return;
      rows.add((header: header, item: null, flatIndex: -1));
      for (final it in section) {
        rows.add((header: null, item: it, flatIndex: flatIdx++));
      }
    }

    appendSection(l10n.cmdSecAssets, assets);
    appendSection(l10n.cmdSecActions, actions);
    appendSection(l10n.cmdSecPages, navs);

    return Focus(
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
          return KeyEventResult.ignored;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
          _moveSelection(1, orderedItems.length, rows);
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
          _moveSelection(-1, orderedItems.length, rows);
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.enter) {
          if (orderedItems.isNotEmpty) {
            _execute(orderedItems[effectiveSelected], rootContext);
            return KeyEventResult.handled;
          }
        }
        if (event.logicalKey == LogicalKeyboardKey.escape) {
          Navigator.of(context).pop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Dialog(
        key: const Key('command_palette_dialog'),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.poolDeckCardRadius),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600, maxHeight: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
                child: Row(
                  children: [
                    Icon(
                      Icons.search_rounded,
                      color: theme.colorScheme.primary,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        key: const Key('command_palette_input'),
                        controller: _searchCtrl,
                        focusNode: _inputFocusNode,
                        autofocus: true,
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          isDense: true,
                          filled: false,
                          hintText: l10n.cmdSearchPlaceholder,
                        ),
                        onChanged: (v) => setState(() {
                          _query = v.trim();
                          _selectedIndex = 0;
                        }),
                        onSubmitted: (_) {
                          if (orderedItems.isNotEmpty) {
                            _execute(
                              orderedItems[effectiveSelected],
                              rootContext,
                            );
                          }
                        },
                      ),
                    ),
                    IconButton(
                      key: const Key('command_palette_clear_or_close_btn'),
                      tooltip: _query.isNotEmpty
                          ? l10n.cmdClearSearch
                          : l10n.cmdCloseEsc,
                      onPressed: () {
                        if (_query.isNotEmpty) {
                          _searchCtrl.clear();
                          setState(() {
                            _query = '';
                            _selectedIndex = 0;
                          });
                          _inputFocusNode.requestFocus();
                        } else {
                          Navigator.of(context).pop();
                        }
                      },
                      icon: Icon(
                        _query.isNotEmpty
                            ? Icons.backspace_outlined
                            : Icons.close_rounded,
                        size: 18,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: orderedItems.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(28),
                        child: Center(
                          child: Text(
                            l10n.cmdNoMatches,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollCtrl,
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        itemCount: rows.length,
                        itemBuilder: (ctx, idx) {
                          final entry = rows[idx];
                          if (entry.header != null) {
                            return Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 10, 16, 4),
                              child: Text(
                                entry.header!,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.6,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            );
                          }
                          final item = entry.item!;
                          final isSelected =
                              entry.flatIndex == effectiveSelected;
                          return MouseRegion(
                            onEnter: (_) {
                              if (_selectedIndex != entry.flatIndex) {
                                setState(
                                  () => _selectedIndex = entry.flatIndex,
                                );
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 1,
                              ),
                              child: Material(
                                color: isSelected
                                    ? theme.colorScheme.primaryContainer
                                        .withValues(alpha: 0.45)
                                    : Colors.transparent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  side: isSelected
                                      ? BorderSide(
                                          color: theme.colorScheme.primary
                                              .withValues(alpha: 0.35),
                                        )
                                      : BorderSide.none,
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: ListTile(
                                  key: Key('command_item_${item.id}'),
                                  selected: isSelected,
                                  dense: true,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  leading: Icon(
                                    item.icon,
                                    size: 19,
                                    color: isSelected
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                                  title: Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          item.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      if (item.requiresProMode) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colors.proBadgeContainer,
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            border: Border.all(
                                              color: colors.proBadge
                                                  .withValues(alpha: 0.35),
                                            ),
                                          ),
                                          child: Text(
                                            l10n.cmdBadgePro,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              color: colors.proBadge,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  subtitle: Text(
                                    item.subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: Icon(
                                    isSelected
                                        ? Icons.keyboard_return_rounded
                                        : Icons.arrow_forward_rounded,
                                    size: 16,
                                    color: isSelected
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                                  onTap: () => _execute(item, rootContext),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              const Divider(height: 1),
              Container(
                key: const Key('command_palette_footer'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(context.poolDeckCardRadius),
                  ),
                ),
                child: Row(
                  children: [
                    const _KbdKeycap(label: '↑↓'),
                    const SizedBox(width: 5),
                    Text(
                      l10n.cmdHintMove,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const _KbdKeycap(label: '↵'),
                    const SizedBox(width: 5),
                    Text(
                      l10n.cmdHintRun,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const _KbdKeycap(label: 'Esc'),
                    const SizedBox(width: 5),
                    Text(
                      l10n.cmdHintClose,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      l10n.cmdMatchCount('${orderedItems.length}'),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KbdKeycap extends StatelessWidget {
  const _KbdKeycap({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.semanticColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          fontFamily: 'monospace',
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
