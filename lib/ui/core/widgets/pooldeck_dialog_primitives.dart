import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';

/// Responsive, keyboard-safe dialog shell used across PoolDeck.
///
/// Always clamps content width against the active viewport, wraps content in a
/// [SingleChildScrollView] so narrow / 1.35x text-scale / soft-keyboard
/// viewports never overflow, and optionally blocks back-button dismissal while
/// [isBusy] is true.
class PoolDeckDialog extends StatelessWidget {
  const PoolDeckDialog({
    super.key,
    this.title,
    required this.content,
    this.actions,
    this.maxWidth = 460,
    this.isBusy = false,
  });

  final Widget? title;
  final Widget content;
  final List<Widget>? actions;
  final double maxWidth;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final effectiveWidth =
        (MediaQuery.sizeOf(context).width - 48).clamp(240.0, maxWidth);
    return PopScope(
      canPop: !isBusy,
      child: AlertDialog(
        scrollable: true,
        title: title,
        content: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: effectiveWidth),
          child: content,
        ),
        actions: actions,
      ),
    );
  }
}

/// Shows a single-field text input modal whose [TextEditingController] is owned
/// by a [StatefulWidget] and disposed strictly in [State.dispose] (after exit
/// animations complete), preventing post-dismissal controller-disposed crashes.
Future<String?> showPoolDeckInputDialog({
  required BuildContext context,
  required String title,
  required String labelText,
  String? hintText,
  String? helperText,
  String initialValue = '',
  Key? fieldKey,
  Key? confirmButtonKey,
  String? cancelLabel,
  String? confirmLabel,
  bool allowEmpty = false,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _PoolDeckSingleInputDialog(
      title: title,
      labelText: labelText,
      hintText: hintText,
      helperText: helperText,
      initialValue: initialValue,
      fieldKey: fieldKey,
      confirmButtonKey: confirmButtonKey,
      cancelLabel: cancelLabel,
      confirmLabel: confirmLabel,
      allowEmpty: allowEmpty,
    ),
  );
}

class _PoolDeckSingleInputDialog extends StatefulWidget {
  const _PoolDeckSingleInputDialog({
    required this.title,
    required this.labelText,
    required this.initialValue,
    required this.allowEmpty,
    this.hintText,
    this.helperText,
    this.fieldKey,
    this.confirmButtonKey,
    this.cancelLabel,
    this.confirmLabel,
  });

  final String title;
  final String labelText;
  final String? hintText;
  final String? helperText;
  final String initialValue;
  final Key? fieldKey;
  final Key? confirmButtonKey;
  final String? cancelLabel;
  final String? confirmLabel;
  final bool allowEmpty;

  @override
  State<_PoolDeckSingleInputDialog> createState() =>
      _PoolDeckSingleInputDialogState();
}

class _PoolDeckSingleInputDialogState
    extends State<_PoolDeckSingleInputDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (!widget.allowEmpty && trimmed.isEmpty) return;
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PoolDeckDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.helperText != null) ...[
            Text(
              widget.helperText!,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
          ],
          TextField(
            key: widget.fieldKey,
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: widget.labelText,
              hintText: widget.hintText,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.cancelLabel ?? l10n.tofuCancel),
        ),
        FilledButton(
          key: widget.confirmButtonKey,
          onPressed: _submit,
          child: Text(widget.confirmLabel ?? l10n.vaultContinue),
        ),
      ],
    );
  }
}

/// Shows a responsive confirmation dialog with optional destructive styling.
Future<bool> showPoolDeckConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  String? cancelLabel,
  bool isDestructive = false,
  Key? confirmButtonKey,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) {
      final l10n = AppLocalizations.of(dialogCtx);
      final colors = dialogCtx.semanticColors;
      return PoolDeckDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(cancelLabel ?? l10n.tofuCancel),
          ),
          FilledButton(
            key: confirmButtonKey,
            style: isDestructive
                ? FilledButton.styleFrom(
                    backgroundColor: colors.criticalFill,
                    foregroundColor: colors.onCriticalFill,
                  )
                : null,
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return ok == true;
}

/// Copies [text] to the system clipboard and displays localized feedback.
Future<void> copyToClipboardWithFeedback(
  BuildContext context,
  String text, {
  String? message,
}) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message ?? AppLocalizations.of(context).copiedToClipboard),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
    ),
  );
}
