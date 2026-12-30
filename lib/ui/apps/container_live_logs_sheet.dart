import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_action_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:provider/provider.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// Real-time TrueNAS container log viewer powered by `app.container_ids` and
/// `core.subscribe('app.container_log_follow:...')`.
///
/// Always unsubscribes on dispose to guarantee zero dangling WebSocket streams.
class ContainerLiveLogsSheet extends StatefulWidget {
  const ContainerLiveLogsSheet({
    super.key,
    required this.appName,
  });

  final String appName;

  static Future<void> show(
    BuildContext context, {
    required String appName,
  }) {
    return showPoolDeckActionSheet<void>(
      context: context,
      desktopWidth: 720,
      builder: (_) => ContainerLiveLogsSheet(appName: appName),
    );
  }

  @override
  State<ContainerLiveLogsSheet> createState() => _ContainerLiveLogsSheetState();
}

class _ContainerLiveLogsSheetState extends State<ContainerLiveLogsSheet> {
  static const int _maxLines = 1000;

  final _filterCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  List<ContainerInfoDto> _containers = const [];
  String? _selectedContainerId;
  bool _loadingContainers = true;
  bool _autoScroll = true;
  bool _streamDisconnected = false;
  String? _error;
  final List<ContainerLogLineDto> _lines = [];
  StreamSubscription<ContainerLogLineDto>? _logSub;

  @override
  void initState() {
    super.initState();
    _loadContainers();
  }

  @override
  void dispose() {
    _logSub?.cancel();
    _logSub = null;
    _filterCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadContainers() async {
    final vm = context.read<DashboardViewModel>();
    setState(() {
      _loadingContainers = true;
      _error = null;
    });
    try {
      final list = await vm.fetchAppContainers(widget.appName);
      if (!mounted) return;
      setState(() {
        _containers = list;
        _selectedContainerId = list.isNotEmpty ? list.first.id : null;
        _loadingContainers = false;
      });
      if (_selectedContainerId != null) {
        _subscribeTo(_selectedContainerId!);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppLocalizations.of(context).formatUserError(e);
        _loadingContainers = false;
      });
    }
  }

  void _subscribeTo(String containerId) {
    _logSub?.cancel();
    _logSub = null;
    setState(() {
      _selectedContainerId = containerId;
      _lines.clear();
      _streamDisconnected = false;
      _error = null;
    });

    final vm = context.read<DashboardViewModel>();
    _logSub = vm
        .subscribeContainerLogs(
          appName: widget.appName,
          containerId: containerId,
          tailLines: 200,
        )
        .listen(
      (line) {
        if (!mounted) return;
        setState(() {
          _streamDisconnected = false;
          _lines.add(line);
          if (_lines.length > _maxLines) {
            _lines.removeRange(0, _lines.length - _maxLines);
          }
        });
        if (_autoScroll) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_scrollCtrl.hasClients) {
              _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
            }
          });
        }
      },
      onError: (Object err) {
        if (!mounted) return;
        setState(() {
          _error = AppLocalizations.of(context).formatUserError(err);
          _streamDisconnected = true;
        });
      },
      onDone: () {
        if (!mounted) return;
        setState(() => _streamDisconnected = true);
      },
    );
  }

  List<ContainerLogLineDto> get _visibleLines {
    final q = _filterCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return _lines;
    return _lines
        .where((l) => l.data.toLowerCase().contains(q))
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.read<DashboardViewModel>();
    final visible = _visibleLines;

    return PoolDeckSheetScaffold(
      title: AppLocalizations.of(context).uiLiveLogs(widget.appName),
      accessScope: SheetAccessScope.readOnlyInspect,
      icon: Icons.terminal_rounded,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_loadingContainers)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_containers.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                _error ??
                    AppLocalizations.of(context)
                        .uiNoActiveContainerInstancesDetected,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            )
          else ...[
            if (_containers.length > 1) _buildContainerSelector(context),
            _buildLogsToolbar(context, visible),
            if (_streamDisconnected && _selectedContainerId != null) ...[
              const SizedBox(height: 8),
              _buildDisconnectedBanner(context),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(
                  color: context.semanticColors.critical,
                  fontSize: 12,
                ),
              ),
            ],
            const SizedBox(height: 10),
            _buildLogsViewport(context, visible),
          ],
        ],
      ),
      actions: [
        OutlinedButton.icon(
          onPressed: () {
            final base = vm.snapshot?.endpoint.nativeWebUiUri;
            if (base != null) {
              vm.openNativeWebUi(
                base.resolve('/ui/apps/installed/${widget.appName}'),
              );
            }
          },
          icon: const Icon(Icons.open_in_new_rounded, size: 16),
          label: Text(AppLocalizations.of(context).uiOpenInTruenas),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).uiClose),
        ),
      ],
    );
  }

  Widget _buildDisconnectedBanner(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.semanticColors;
    return Container(
      key: const Key('live_logs_disconnected_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.attentionContainer,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.attention.withValues(alpha: 0.45)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 6,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.link_off_rounded,
                size: 16,
                color: colors.attention,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  l10n.appLogsStreamDisconnected,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.attention,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
            ],
          ),
          TextButton.icon(
            key: const Key('live_logs_reconnect_btn'),
            onPressed: _selectedContainerId == null
                ? null
                : () => _subscribeTo(_selectedContainerId!),
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: Text(l10n.appLogsReconnect),
          ),
        ],
      ),
    );
  }

  Widget _buildContainerSelector(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DropdownButtonFormField<String>(
        key: const Key('live_logs_container_selector'),
        initialValue: _selectedContainerId,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: AppLocalizations.of(context).uiContainerInstance,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        items: _containers
            .map(
              (c) => DropdownMenuItem(
                value: c.id,
                child: Text(
                  '${c.serviceName} (${c.state}) · ${c.id.length > 12 ? c.id.substring(0, 12) : c.id}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            )
            .toList(),
        onChanged: (v) {
          if (v != null && v != _selectedContainerId) {
            _subscribeTo(v);
          }
        },
      ),
    );
  }

  Widget _buildLogsToolbar(
    BuildContext context,
    List<ContainerLogLineDto> visible,
  ) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        Expanded(
          child: TextField(
            key: const Key('live_logs_filter_input'),
            controller: _filterCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              hintText: l10n.uiFilterLogLines,
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          key: const Key('live_logs_autoscroll_btn'),
          tooltip: _autoScroll
              ? l10n.uiPauseAutoScroll
              : l10n.uiResumeAutoScroll,
          icon: Icon(
            _autoScroll
                ? Icons.pause_circle_outline_rounded
                : Icons.play_circle_outline_rounded,
          ),
          onPressed: () => setState(() => _autoScroll = !_autoScroll),
        ),
        IconButton(
          key: const Key('live_logs_clear_btn'),
          tooltip: l10n.uiClearView,
          icon: const Icon(Icons.cleaning_services_outlined),
          onPressed: () => setState(() => _lines.clear()),
        ),
        IconButton(
          key: const Key('live_logs_copy_btn'),
          tooltip: l10n.uiCopyVisibleLogs,
          icon: const Icon(Icons.copy_rounded),
          onPressed: visible.isEmpty
              ? null
              : () {
                  final text = visible.map((l) => l.data).join('\n');
                  Clipboard.setData(ClipboardData(text: text));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        l10n.uiCopiedLogLines(visible.length.toString()),
                      ),
                    ),
                  );
                },
        ),
      ],
    );
  }

  Widget _buildLogsViewport(
    BuildContext context,
    List<ContainerLogLineDto> visible,
  ) {
    return Container(
      key: const Key('live_logs_viewport'),
      height: 320,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: context.semanticColors.terminalBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      child: visible.isEmpty
          ? Center(
              child: Text(
                AppLocalizations.of(context).uiWaitingForContainerLogStream,
                style: TextStyle(
                  color: context.semanticColors.terminalForeground
                      .withValues(alpha: 0.72),
                  fontFamily: 'monospace',
                  fontFamilyFallback: kPoolDeckMonoFontFallback,
                  fontSize: 12,
                ),
              ),
            )
          : ListView.builder(
              controller: _scrollCtrl,
              padding: EdgeInsets.zero,
              itemCount: visible.length,
              itemBuilder: (_, idx) => SelectableText(
                visible[idx].data,
                style: TextStyle(
                  color: context.semanticColors.terminalForeground,
                  fontFamily: 'monospace',
                  fontFamilyFallback: kPoolDeckMonoFontFallback,
                  fontSize: 12,
                  height: 1.28,
                ),
              ),
            ),
    );
  }
}
