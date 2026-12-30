#!/usr/bin/env dart
// Permanent zero-allowlist, zero-ratchet AST Architecture, Security, A11y,
// Test-Honesty & Design-System Guardrail Gate (AG-01 .. AG-27) for PoolDeck v1.7.0+.
//
// Powered by `package:analyzer` `parseString()` syntactic AST visitors.
//
// Usage:
//   dart run tool/arch_guard/check_architecture.dart

import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/line_info.dart';

class GuardViolation {
  const GuardViolation({
    required this.ruleId,
    required this.filePath,
    required this.line,
    required this.message,
  });

  final String ruleId;
  final String filePath;
  final int line;
  final String message;

  @override
  String toString() => '[$ruleId] $filePath:$line — $message';
}

const int kSingleFileLocLimit = 900;
const int kLibraryClusterLocLimit = 1200;
const int kMethodBodyLocLimit = 120;
const int kBuildMethodLocLimit = 160;

const Set<String> _bannedRawColorHues = {
  'blue', 'red', 'green', 'orange', 'amber', 'teal', 'purple', 'indigo',
  'grey', 'pink', 'cyan', 'yellow', 'lime', 'brown', 'deepOrange',
  'deepPurple', 'lightBlue', 'lightGreen', 'blueGrey',
};

const Set<String> _shadowEnFields = {
  'titleEn', 'detailEn', 'labelEn', 'hintEn', 'descriptionEn', 'taglineEn',
};

const Set<String> _vaultPrefMethods = {
  'getPreference', 'setPreference', 'deletePreference',
};

const Set<String> _vaultTargetNames = {
  'SecureVaultService', 'KeychainSecureVaultService',
  'InMemorySecureVaultService', 'vaultService', 'vault',
};

const Set<String> _sessionScopedDomainLoaderMethods = {
  'loadAll',
  'loadNfsAndBlock',
  'loadAccounts',
  'loadSmbStatus',
  'loadWebShare',
  'loadS3',
  'loadNetwork',
  'loadAutomation',
  'loadNotifications',
  'loadServices',
  'loadSecurity',
  'loadGeneralAndKeys',
  'loadDeepAuditContext',
};

final RegExp _hostTargetPattern = RegExp(
  r'(?:host|endpoint|address|authority|uri|ip|server|target|rawHost|rawAddr|lanHost|remoteHost)',
  caseSensitive: false,
);
final RegExp _cjkRegex = RegExp(r'[\u4e00-\u9fff]');
final RegExp _lsblkFlagRegex = RegExp(r'lsblk\s+-([A-Za-z]+)');
final RegExp _underscoreBaseClassRegex = RegExp(r'^_[A-Za-z0-9_]+Base$');

List<File> listDartFiles(String dirPath) {
  final dir = Directory(dirPath);
  if (!dir.existsSync()) return const [];
  final files = <File>[];
  for (final entity in dir.listSync(recursive: true, followLinks: false)) {
    if (entity is File && entity.path.endsWith('.dart')) {
      files.add(entity);
    }
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  return files;
}

String normalizePath(String p) => p.replaceAll('\\', '/');

int countLoc(String raw) {
  final lines = raw.split('\n');
  return raw.endsWith('\n') ? lines.length - 1 : lines.length;
}

String _resolveRelativePath(String fromFile, String relUri) {
  final fromDir = File(fromFile).parent.uri;
  final resolved = fromDir.resolve(relUri);
  final cwdUri = Directory.current.uri;
  final absStr = resolved.toFilePath();
  final cwdStr = cwdUri.toFilePath();
  final rel = absStr.startsWith(cwdStr) ? absStr.substring(cwdStr.length) : absStr;
  return normalizePath(rel);
}

({String? receiver, String name, ArgumentList args})? _extractCall(AstNode node) {
  if (node is MethodInvocation) {
    return (
      receiver: node.target?.toSource(),
      name: node.methodName.name,
      args: node.argumentList,
    );
  }
  if (node is InstanceCreationExpression) {
    final typeName = node.constructorName.type.name.lexeme;
    final ctorName = node.constructorName.name?.name;
    if (ctorName != null) {
      return (receiver: typeName, name: ctorName, args: node.argumentList);
    }
    return (receiver: null, name: typeName, args: node.argumentList);
  }
  return null;
}

bool _hasNamedArg(ArgumentList args, String name) =>
    args.arguments.whereType<NamedArgument>().any((a) => a.name.lexeme == name);

NamedArgument? _findNamedArg(ArgumentList args, String name) {
  for (final a in args.arguments.whereType<NamedArgument>()) {
    if (a.name.lexeme == name) return a;
  }
  return null;
}

/// Returns true if [body] is a pure declarative lookup switch or pure
/// data-only literal/fixture seeder (NEVER a Flutter `Widget build()` or
/// widget-constructing UI helper).
bool _isPureDeclarativeBody(
  FunctionBody body, {
  required bool isWidgetBuild,
}) {
  if (isWidgetBuild) return false;
  if (body is ExpressionFunctionBody) {
    final expr = body.expression;
    return expr is SwitchExpression ||
        ((expr is ListLiteral || expr is SetOrMapLiteral) &&
            !_containsWidgetOrLogicNodes(expr));
  }
  if (body is BlockFunctionBody) {
    final stmts = body.block.statements;
    if (stmts.isEmpty) return true;
    if (stmts.length == 1) {
      final only = stmts.first;
      if (only is ReturnStatement) {
        final expr = only.expression;
        if (expr == null) return true;
        return expr is SwitchExpression ||
            ((expr is ListLiteral || expr is SetOrMapLiteral) &&
                !_containsWidgetOrLogicNodes(expr));
      }
      if (only is SwitchStatement) {
        return only.members.every(
          (m) =>
              m.statements.length <= 2 &&
              m.statements.every(
                (s) =>
                    s is ReturnStatement ||
                    s is BreakStatement ||
                    s is ExpressionStatement,
              ),
        );
      }
    }
    // Pure data-only fixture seeders: assignments / `.addAll([...])` / `.add({...})`
    // with zero control-flow, zero collection-if/for, zero lambdas, and zero
    // widget/object constructor calls.
    var hasLogicOrWidgets = false;
    var literalItemCount = 0;
    body.block.accept(
      _ClosureVisitor(
        onNode: (n) {
          if (n is IfStatement ||
              n is ForStatement ||
              n is WhileStatement ||
              n is DoStatement ||
              n is TryStatement ||
              n is SwitchStatement ||
              n is IfElement ||
              n is ForElement ||
              n is ConditionalExpression ||
              n is FunctionExpression ||
              n is InstanceCreationExpression) {
            hasLogicOrWidgets = true;
          } else if (n is MethodInvocation) {
            final name = n.methodName.name;
            final isDataCollectionAdd =
                n.target != null && (name == 'add' || name == 'addAll');
            if (!isDataCollectionAdd) {
              hasLogicOrWidgets = true;
            }
          } else if (n is SetOrMapLiteral || n is ListLiteral) {
            literalItemCount++;
          }
        },
      ),
    );
    if (!hasLogicOrWidgets && literalItemCount >= 8) {
      return true;
    }
  }
  return false;
}

bool _containsWidgetOrLogicNodes(AstNode node) {
  var found = false;
  node.accept(
    _ClosureVisitor(
      onNode: (n) {
        if (n is IfElement ||
            n is ForElement ||
            n is ConditionalExpression ||
            n is FunctionExpression ||
            n is InstanceCreationExpression) {
          found = true;
        }
      },
    ),
  );
  return found;
}

class _ClosureVisitor extends GeneralizingAstVisitor<void> {
  _ClosureVisitor({required this.onNode});
  final void Function(AstNode node) onNode;

  @override
  void visitNode(AstNode node) {
    onNode(node);
    super.visitNode(node);
  }
}

class _LibFileAstChecker extends RecursiveAstVisitor<void> {
  _LibFileAstChecker({
    required this.path,
    required this.lineInfo,
    required this.violations,
  })  : isGeneratedL10n = path.startsWith('lib/l10n/generated/'),
        isL10nDir = path.startsWith('lib/l10n/'),
        isDemoDir = path.startsWith('lib/data/services/demo/'),
        isDomainDir = path.startsWith('lib/domain/'),
        isUiDir = path.startsWith('lib/ui/'),
        isUiL10nDir = path.startsWith('lib/ui/core/l10n/'),
        isViewModelDir = path.startsWith('lib/ui/shared_view_models/'),
        isThemeDir = path.startsWith('lib/ui/core/theme/'),
        isLogoFile = path == 'lib/ui/core/widgets/pooldeck_logo.dart',
        isQrFile = path == 'lib/ui/core/widgets/qr_code_widget.dart',
        isTransportDir = path.startsWith('lib/data/services/transport/'),
        isCriticalCatchDir = path.startsWith('lib/data/services/os_bridge/') ||
            path.startsWith('lib/data/services/transport/') ||
            path.startsWith('lib/domain/guardrails/') ||
            path.startsWith('lib/data/repositories/');

  final String path;
  final LineInfo lineInfo;
  final List<GuardViolation> violations;

  final bool isGeneratedL10n;
  final bool isL10nDir;
  final bool isDemoDir;
  final bool isDomainDir;
  final bool isUiDir;
  final bool isUiL10nDir;
  final bool isViewModelDir;
  final bool isThemeDir;
  final bool isLogoFile;
  final bool isQrFile;
  final bool isTransportDir;
  final bool isCriticalCatchDir;

  int _line(int offset) => lineInfo.getLocation(offset).lineNumber;

  void _add(String ruleId, int offset, String message) {
    violations.add(
      GuardViolation(
        ruleId: ruleId,
        filePath: path,
        line: _line(offset),
        message: message,
      ),
    );
  }

  void _checkCallableSize(
    String name,
    FunctionBody body,
    int nameOffset, {
    required bool isWidgetBuild,
  }) {
    if (isGeneratedL10n) return;
    if (body is EmptyFunctionBody) return;
    if (_isPureDeclarativeBody(body, isWidgetBuild: isWidgetBuild)) return;
    final startLine = _line(body.offset);
    final endLine = _line(body.end);
    final bodyLoc = endLine - startLine + 1;
    final limit = isWidgetBuild ? kBuildMethodLocLimit : kMethodBodyLocLimit;
    if (bodyLoc > limit) {
      _add(
        'AG-01',
        nameOffset,
        '${isWidgetBuild ? 'Widget build()' : 'Method/function `$name`'} is $bodyLoc LOC (hard limit is $limit LOC; extract focused helpers/widgets).',
      );
    }
  }

  @override
  void visitImportDirective(ImportDirective node) {
    final uri = node.uri.stringValue ?? '';
    // AG-02(a): UI (excl. shared_view_models) must not import data/services or data/adapters
    if (isUiDir &&
        !isViewModelDir &&
        (uri.startsWith('package:pooldeck/data/services/') ||
            uri.startsWith('package:pooldeck/data/adapters/'))) {
      _add(
        'AG-02',
        node.offset,
        'UI layer must not import data/services or data/adapters directly; route through Domain models or ViewModel facade.',
      );
    }
    // AG-02(b): Domain must stay pure Dart
    if (isDomainDir &&
        (uri.startsWith('package:flutter/') ||
            uri.startsWith('package:material_ui/') ||
            uri.startsWith('package:pooldeck/ui/') ||
            uri.startsWith('package:pooldeck/data/adapters/') ||
            uri.startsWith('package:pooldeck/data/services/') ||
            uri.startsWith('package:pooldeck/data/repositories/'))) {
      _add(
        'AG-02',
        node.offset,
        'Domain layer must stay pure Dart and must not import Flutter, UI, or Data adapters/services/repositories.',
      );
    }
    // AG-23: Zero test infrastructure imported into production lib/
    if (uri.contains('truenas_schema_validator') ||
        uri.startsWith('package:flutter_test/')) {
      _add(
        'AG-23',
        node.offset,
        'Production lib/ must never import test infrastructure (`$uri`).',
      );
    }
    super.visitImportDirective(node);
  }

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    final clsName = node.namePart.typeName.lexeme;
    final superName = node.extendsClause?.superclass.name.lexeme;
    final mixinNames = node.withClause?.mixinTypes
            .map((t) => t.name.lexeme)
            .toSet() ??
        const <String>{};

    // AG-01: Ban artificial `abstract class _*Base` inheritance shells
    if (!isGeneratedL10n &&
        node.abstractKeyword != null &&
        _underscoreBaseClassRegex.hasMatch(clsName)) {
      _add(
        'AG-01',
        node.offset,
        'Artificial inheritance shell `abstract class $clsName` is forbidden; extract standalone collaborator classes instead of mixin-splitting.',
      );
    }

    // AG-14: Every ChangeNotifier in shared_view_models must extend SessionScopedViewModel or mix in SafeChangeNotifier
    if (isViewModelDir &&
        path != 'lib/ui/shared_view_models/session_scoped_view_model.dart') {
      final extendsCn = superName == 'ChangeNotifier';
      final mixesCn = mixinNames.contains('ChangeNotifier');
      if (extendsCn || mixesCn) {
        final usesSafe = mixinNames.contains('SafeChangeNotifier') ||
            superName == 'SessionScopedViewModel';
        if (!usesSafe) {
          _add(
            'AG-14',
            node.offset,
            'ChangeNotifier `$clsName` must extend SessionScopedViewModel or mix in SafeChangeNotifier.',
          );
        }
      }
    }

    // AG-20: TrueNasJobFailedException must NOT extend TrueNasConnectionException
    // (lives in lib/domain/models/transport_models.dart, so check across all lib/).
    if (clsName == 'TrueNasJobFailedException' &&
        superName == 'TrueNasConnectionException') {
      _add(
        'AG-20',
        node.offset,
        'TrueNasJobFailedException must NOT extend TrueNasConnectionException (otherwise allowDisconnectAsReboot swallows FAILED jobs).',
      );
    }

    super.visitClassDeclaration(node);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    final name = node.name.lexeme;
    final isBuild = name == 'build' &&
        (node.returnType?.toSource() == 'Widget' ||
            (node.parameters?.parameters.length == 1 &&
                (node.parameters!.parameters.first.toSource()
                    .contains('BuildContext'))));
    _checkCallableSize(name, node.body, node.name.offset, isWidgetBuild: isBuild);

    // AG-10: Zero SecureVaultService preference method declarations
    if (_vaultPrefMethods.contains(name)) {
      _add(
        'AG-10',
        node.offset,
        'SecureVaultService must not declare preference method `$name`; use UiPreferencesStore.',
      );
    }

    // AG-18: Local TextEditingController created before showDialog & disposed synchronously
    if (isUiDir) {
      _checkLocalTextControllerDispose(node.body);
    }

    // AG-22: Never call setState synchronously inside didUpdateWidget
    if (isUiDir && name == 'didUpdateWidget') {
      _checkSyncSetStateInDidUpdateWidget(node.body);
    }

    // AG-27(a): Never invoke SessionScopedViewModel domain loaders inside initState()
    // (including inside addPostFrameCallback / microtask closures nested in initState).
    if (isUiDir && !isViewModelDir && name == 'initState') {
      _checkSessionLoaderInInitState(node.body);
    }

    super.visitMethodDeclaration(node);
  }

  @override
  void visitFieldDeclaration(FieldDeclaration node) {
    // AG-27(b): Ban `_initialLoadRequested` boolean fields in lib/ui/ State classes.
    if (isUiDir && !isViewModelDir) {
      for (final variable in node.fields.variables) {
        if (variable.name.lexeme == '_initialLoadRequested') {
          _add(
            'AG-27',
            variable.offset,
            'Declaring `_initialLoadRequested` in lib/ui/ State classes breaks across server switches in IndexedStack; use SessionScopedLoader<T> instead.',
          );
        }
      }
    }
    super.visitFieldDeclaration(node);
  }

  void _checkSessionLoaderInInitState(FunctionBody body) {
    body.accept(
      _ClosureVisitor(
        onNode: (n) {
          String? methodName;
          if (n is MethodInvocation &&
              _sessionScopedDomainLoaderMethods.contains(n.methodName.name)) {
            methodName = n.methodName.name;
          } else if (n is PropertyAccess &&
              _sessionScopedDomainLoaderMethods.contains(n.propertyName.name)) {
            methodName = n.propertyName.name;
          } else if (n is PrefixedIdentifier &&
              _sessionScopedDomainLoaderMethods.contains(n.identifier.name)) {
            methodName = n.identifier.name;
          }
          if (methodName != null) {
            _add(
              'AG-27',
              n.offset,
              'Calling SessionScopedViewModel domain loader `$methodName` inside initState() breaks server switches in IndexedStack; wrap the view in SessionScopedLoader<T> instead.',
            );
          }
        },
      ),
    );
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    final name = node.name.lexeme;
    _checkCallableSize(
      name,
      node.functionExpression.body,
      node.name.offset,
      isWidgetBuild: false,
    );
    if (_vaultPrefMethods.contains(name)) {
      _add(
        'AG-10',
        node.offset,
        'SecureVaultService preference function `$name` is forbidden; use UiPreferencesStore.',
      );
    }
    if (isUiDir) {
      _checkLocalTextControllerDispose(node.functionExpression.body);
    }
    super.visitFunctionDeclaration(node);
  }

  void _checkLocalTextControllerDispose(FunctionBody body) {
    if (body is! BlockFunctionBody) return;
    final block = body.block;
    final localControllers = <String, int>{};
    var hasModalCall = false;
    final disposedTargets = <String>{};

    block.accept(
      _ClosureVisitor(
        onNode: (n) {
          if (n is VariableDeclaration) {
            final init = n.initializer;
            if (init != null) {
              final call = _extractCall(init);
              if (call != null &&
                  call.receiver == null &&
                  call.name == 'TextEditingController') {
                localControllers[n.name.lexeme] = n.offset;
              }
            }
          } else if (n is MethodInvocation) {
            final mName = n.methodName.name;
            if (mName == 'showDialog' || mName == 'showModalBottomSheet') {
              hasModalCall = true;
            } else if (mName == 'dispose' && n.target is SimpleIdentifier) {
              disposedTargets.add((n.target as SimpleIdentifier).name);
            }
          }
        },
      ),
    );

    if (hasModalCall) {
      for (final entry in localControllers.entries) {
        if (disposedTargets.contains(entry.key)) {
          _add(
            'AG-18',
            entry.value,
            'Local TextEditingController `${entry.key}` disposed around showDialog crashes during dialog exit animation; own controllers inside a StatefulWidget / showPoolDeckInputDialog.',
          );
        }
      }
    }
  }

  void _checkSyncSetStateInDidUpdateWidget(FunctionBody body) {
    // Visit statements directly inside didUpdateWidget WITHOUT descending into
    // FunctionExpression closures (like addPostFrameCallback((_) => setState(...))).
    void scan(AstNode node) {
      if (node is FunctionExpression) return;
      if (node is MethodInvocation &&
          node.target == null &&
          node.methodName.name == 'setState') {
        _add(
          'AG-22',
          node.offset,
          'Calling setState() synchronously inside didUpdateWidget() risks build-phase exceptions; assign fields directly and defer async work via addPostFrameCallback.',
        );
        return;
      }
      node.visitChildren(_DirectChildVisitor(scan));
    }

    scan(body);
  }

  @override
  void visitCatchClause(CatchClause node) {
    // AG-07: Zero empty catch/on blocks in critical directories
    if (isCriticalCatchDir && node.body.statements.isEmpty) {
      _add(
        'AG-07',
        node.offset,
        'Silent empty catch/on block is forbidden in security/transport/guardrail/repository modules; log or propagate.',
      );
    }
    super.visitCatchClause(node);
  }

  @override
  void visitIfStatement(IfStatement node) {
    // AG-20: Never guard controller.addError() with `if (controller.hasListener)`
    if (isTransportDir) {
      final condSrc = node.expression.toSource();
      if (condSrc.contains('.hasListener')) {
        var callsAddError = false;
        node.thenStatement.accept(
          _ClosureVisitor(
            onNode: (n) {
              if (n is MethodInvocation && n.methodName.name == 'addError') {
                callsAddError = true;
              }
            },
          ),
        );
        if (callsAddError) {
          _add(
            'AG-20',
            node.offset,
            'Never guard controller.addError() with `if (controller.hasListener)` — pre-listener job errors must buffer cleanly.',
          );
        }
      }
    }
    super.visitIfStatement(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final name = node.name;
    // AG-09: Zero isZh / isChinese anywhere in hand-written lib/
    if (!isGeneratedL10n && (name == 'isZh' || name == 'isChinese')) {
      _add(
        'AG-09',
        node.offset,
        'Identifier `$name` is forbidden in lib/; use AppLocalizations / LocalizedMessage or explicit metadata preference flags.',
      );
    }
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    _checkPropertyAccess(node.target, node.propertyName.name, node.offset);
    super.visitPropertyAccess(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    _checkPropertyAccess(node.prefix, node.identifier.name, node.offset);
    // AG-06: Raw Colors.<hue>
    if (isUiDir &&
        !isThemeDir &&
        !isQrFile &&
        node.prefix.name == 'Colors' &&
        _bannedRawColorHues.contains(node.identifier.name)) {
      _add(
        'AG-06',
        node.offset,
        'Raw Colors.${node.identifier.name} bypasses PoolDeckSemanticColors / Theme.colorScheme.',
      );
    }
    super.visitPrefixedIdentifier(node);
  }

  void _checkPropertyAccess(Expression? target, String prop, int offset) {
    // AG-13: Raw English shadow fields leaked in lib/ui/ outside lib/ui/core/l10n/
    if (isUiDir && !isUiL10nDir && _shadowEnFields.contains(prop)) {
      _add(
        'AG-13',
        offset,
        'Raw English shadow field `.$prop` must not be rendered in UI; resolve via LocalizedMessage / AppLocalizations.',
      );
    }
    // AG-04: Naive `.split(':').first` host extraction
    if (prop == 'first' && target is MethodInvocation) {
      if (target.methodName.name == 'split' &&
          target.argumentList.arguments.length == 1) {
        final arg = target.argumentList.arguments.first;
        if (arg is SimpleStringLiteral && arg.value == ':') {
          final targetSrc = target.target?.toSource() ?? '';
          if (_hostTargetPattern.hasMatch(targetSrc)) {
            _add(
              'AG-04',
              offset,
              'Naive `.split(\':\').first` breaks IPv6 literals; use EndpointAddress.extractHost.',
            );
          }
        }
      }
    }
  }

  @override
  void visitNamedArgument(NamedArgument node) {
    // AG-05: fontSize < 11.0 in lib/ui/
    if (isUiDir && node.name.lexeme == 'fontSize') {
      final expr = node.argumentExpression;
      final numVal = switch (expr) {
        IntegerLiteral() => expr.value?.toDouble(),
        DoubleLiteral() => expr.value,
        _ => null,
      };
      if (numVal != null && numVal < 11.0) {
        _add(
          'AG-05',
          node.offset,
          'fontSize: $numVal is below the 11.0dp accessibility floor.',
        );
      }
    }
    super.visitNamedArgument(node);
  }

  @override
  void visitSimpleStringLiteral(SimpleStringLiteral node) {
    _checkStringContent(node.value, node.offset);
    super.visitSimpleStringLiteral(node);
  }

  @override
  void visitStringInterpolation(StringInterpolation node) {
    final literalText = node.elements
        .whereType<InterpolationString>()
        .map((e) => e.value)
        .join();
    _checkStringContent(literalText, node.offset);
    super.visitStringInterpolation(node);
  }

  void _checkStringContent(String text, int offset) {
    // AG-09: Zero CJK string literals outside lib/l10n/ and lib/data/services/demo/
    if (!isL10nDir && !isDemoDir && _cjkRegex.hasMatch(text)) {
      _add(
        'AG-09',
        offset,
        'Raw CJK string literal outside lib/l10n/ is forbidden; move copy to app_en.arb + app_zh.arb.',
      );
    }
    // AG-08: lsblk must include -p and smartctl must not use || true
    if (isDomainDir && text.contains('lsblk')) {
      final m = _lsblkFlagRegex.firstMatch(text);
      if (m != null && !m.group(1)!.contains('p')) {
        _add(
          'AG-08',
          offset,
          'lsblk command template must include `-p` (full /dev/... path).',
        );
      }
    }
    if (isDomainDir && text.contains('smartctl') && text.contains('|| true')) {
      _add(
        'AG-08',
        offset,
        'smartctl command must not suppress exit codes with `|| true`.',
      );
    }
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    _checkCall(node);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    _checkCall(node);
    super.visitMethodInvocation(node);
  }

  void _checkCall(AstNode node) {
    final call = _extractCall(node);
    if (call == null) return;
    final recv = call.receiver;
    final name = call.name;
    final args = call.args;

    // AG-03: Zero Process.runSync anywhere in lib/
    if (recv == 'Process' && name == 'runSync') {
      _add(
        'AG-03',
        node.offset,
        'Process.runSync blocks the UI isolate; use async Process.run.',
      );
    }

    // AG-10: Zero SecureVaultService preference calls
    if (_vaultPrefMethods.contains(name) &&
        (recv == null || _vaultTargetNames.any((t) => recv.contains(t)))) {
      _add(
        'AG-10',
        node.offset,
        'SecureVaultService must not store UI preferences; use UiPreferencesStore.',
      );
    }

    // AG-17: JobProgressDialog must use lazy `startJob:` (never `progressStream:`)
    if (recv == null &&
        name == 'JobProgressDialog' &&
        _hasNamedArg(args, 'progressStream')) {
      _add(
        'AG-17',
        node.offset,
        'JobProgressDialog(progressStream: ...) is forbidden; pass lazy `startJob: () => ...` so rebuilds never re-dispatch side-effecting RPCs.',
      );
    }

    // AG-23: Ban runtimeType.toString().contains('Test') in production lib/
    if (name == 'contains' && recv != null && recv.contains('runtimeType.toString()')) {
      final firstArg = args.arguments.isNotEmpty ? args.arguments.first : null;
      if (firstArg is SimpleStringLiteral &&
          (firstArg.value.contains('Test') ||
              firstArg.value.contains('WidgetTester'))) {
        _add(
          'AG-23',
          node.offset,
          'Production lib/ must not sniff test bindings via `runtimeType.toString().contains(\'${firstArg.value}\')`; inject a clean service bridge.',
        );
      }
    }

    if (!isUiDir) return;

    // AG-05: No Transform.scale wrapping Switch
    if (recv == 'Transform' && name == 'scale') {
      var wrapsSwitch = false;
      args.accept(
        _ClosureVisitor(
          onNode: (n) {
            final c = _extractCall(n);
            if (c != null &&
                ((c.receiver == null && c.name == 'Switch') ||
                    (c.receiver == 'Switch' && c.name == 'adaptive'))) {
              wrapsSwitch = true;
            }
          },
        ),
      );
      if (wrapsSwitch) {
        _add(
          'AG-05',
          node.offset,
          'Transform.scale around Switch breaks touch targets and visual rhythm; use native Switch sizing.',
        );
      }
    }

    // AG-06: BorderRadius.circular(18) banned (including inside ternary/parenthesized branches)
    if (!isThemeDir &&
        !isQrFile &&
        recv == 'BorderRadius' &&
        name == 'circular' &&
        args.arguments.length == 1 &&
        _containsNumericLiteral(args.arguments.first, 18.0)) {
      _add(
        'AG-06',
        node.offset,
        'BorderRadius.circular(18) is banned; use PoolDeckRadius.card (16) or .dialog (20).',
      );
    }

    // AG-06: Hardcoded Color(0x...) outside theme & logo
    if (!isThemeDir &&
        !isLogoFile &&
        recv == null &&
        name == 'Color' &&
        args.arguments.length == 1) {
      final src = args.arguments.first.toSource();
      if (src.startsWith('0x') || src.startsWith('0X')) {
        _add(
          'AG-06',
          node.offset,
          'Hardcoded Color($src) is forbidden outside lib/ui/core/theme/; move to theme/palette tokens.',
        );
      }
    }

    // AG-06: FilledButton.styleFrom(backgroundColor: colors.critical/attention/healthy)
    if (recv == 'FilledButton' && name == 'styleFrom') {
      final bg = _findNamedArg(args, 'backgroundColor');
      if (bg != null) {
        final src = bg.argumentExpression.toSource();
        if (src == 'colors.critical' ||
            src == 'colors.attention' ||
            src == 'colors.healthy') {
          _add(
            'AG-06',
            node.offset,
            'FilledButton backgroundColor must use colors.criticalFill / colors.attentionFill / colors.healthyFill (never text-foreground $src).',
          );
        }
      }
    }

    // AG-15: Every IconButton must specify `tooltip:`
    if (!isThemeDir &&
        path != 'lib/ui/core/widgets/pooldeck_toolbar_icon_button.dart' &&
        ((recv == null && name == 'IconButton') ||
            (recv == 'IconButton' &&
                (name == 'filled' ||
                    name == 'filledTonal' ||
                    name == 'outlined')))) {
      if (!_hasNamedArg(args, 'tooltip')) {
        _add(
          'AG-15',
          node.offset,
          'IconButton is missing `tooltip:` (required for screen-reader accessibility and hover labels).',
        );
      }
    }

    // AG-24(a): Forbid direct write-mode DryRunPreviewDialog in lib/ui/ outside PoolDeckActionRunner
    if (recv == null &&
        name == 'DryRunPreviewDialog' &&
        path != 'lib/ui/core/controllers/pooldeck_action_runner.dart') {
      final roArg = _findNamedArg(args, 'readOnlyPreview');
      final isReadOnlyPreview = roArg?.argumentExpression is BooleanLiteral &&
          (roArg!.argumentExpression as BooleanLiteral).value == true;
      if (!isReadOnlyPreview) {
        _add(
          'AG-24',
          node.offset,
          'Direct DryRunPreviewDialog(...) in lib/ui/ bypasses SessionAccessPolicy; route write confirmations through PoolDeckActionRunner (or pass readOnlyPreview: true for read-only RPC audit viewers).',
        );
      }
    }

    // AG-24(b): Forbid unlocking Read-Only mode via setClientReadOnly(...) outside UnlockFullAdminCoordinator
    if (name == 'setClientReadOnly' &&
        path != 'lib/ui/core/controllers/session_access_policy.dart' &&
        path != 'lib/ui/shared_view_models/connection_view_model.dart') {
      final firstArg = args.arguments.isNotEmpty ? args.arguments.first : null;
      final isExplicitLockOnly =
          firstArg is BooleanLiteral && firstArg.value == true;
      if (!isExplicitLockOnly) {
        _add(
          'AG-24',
          node.offset,
          'Calling setClientReadOnly(...) to unlock or toggle in lib/ui/ bypasses Biometric Lock; use UnlockFullAdminCoordinator.unlockWithConfirmationAndBiometrics().',
        );
      }
    }

    // AG-25: Disabled-state color hygiene on buttons, outlined borders, menus & chips
    _checkDisabledButtonColors(node, recv, name, args);

    // AG-26: Any SnackBar with a non-null `action:` MUST explicitly pass `persist: false`
    // because Flutter 3.38+ Material 3 defaults `persist = action != null` (infinite sticky bar).
    if (recv == null && name == 'SnackBar') {
      final actionArg = _findNamedArg(args, 'action');
      if (actionArg != null && actionArg.argumentExpression is! NullLiteral) {
        final persistArg = _findNamedArg(args, 'persist');
        final hasExplicitFalse = persistArg != null &&
            persistArg.argumentExpression is BooleanLiteral &&
            (persistArg.argumentExpression as BooleanLiteral).value == false;
        if (!hasExplicitFalse) {
          _add(
            'AG-26',
            node.offset,
            'SnackBar with a non-null `action:` defaults to `persist: true` (never auto-dismisses) in Flutter Material 3; explicitly pass `persist: false`.',
          );
        }
      }
    }

    // AG-19: showDialog builder must use its builder parameter context, not outer `context`
    if (recv == null && name == 'showDialog') {
      final builderArg = _findNamedArg(args, 'builder');
      if (builderArg?.argumentExpression is FunctionExpression) {
        final fn = builderArg!.argumentExpression as FunctionExpression;
        final params = fn.parameters?.parameters;
        if (params != null && params.isNotEmpty) {
          final paramName = params.first.name?.lexeme ?? '';
          if (paramName.isNotEmpty && paramName != 'context') {
            var capturesOuter = false;
            fn.body.accept(
              _ClosureVisitor(
                onNode: (n) {
                  if (n is MethodInvocation &&
                      n.methodName.name == 'of' &&
                      n.argumentList.arguments.length == 1 &&
                      n.argumentList.arguments.first.toSource() == 'context') {
                    final t = n.target?.toSource();
                    if (t == 'AppLocalizations' ||
                        t == 'Theme' ||
                        t == 'Navigator') {
                      capturesOuter = true;
                    }
                  } else if (n is PrefixedIdentifier &&
                      n.prefix.name == 'context' &&
                      n.identifier.name == 'semanticColors') {
                    capturesOuter = true;
                  } else if (n is PropertyAccess &&
                      n.target?.toSource() == 'context' &&
                      n.propertyName.name == 'semanticColors') {
                    capturesOuter = true;
                  }
                },
              ),
            );
            if (capturesOuter) {
              _add(
                'AG-19',
                node.offset,
                'showDialog builder parameter `$paramName` captures outer `context` via AppLocalizations/Theme/Navigator/semanticColors; use `$paramName` instead.',
              );
            }
          }
        }
      }
    }
  }
  bool _exprCanBeNull(AstNode expr) => switch (expr) {
        NullLiteral() => true,
        ParenthesizedExpression() => _exprCanBeNull(expr.expression),
        ConditionalExpression() =>
          _exprCanBeNull(expr.thenExpression) ||
              _exprCanBeNull(expr.elseExpression),
        _ => false,
      };

  void _checkChildColorArgs(
    AstNode subtree, {
    required bool allowNullBranch,
    required String controlName,
  }) {
    subtree.accept(
      _ClosureVisitor(
        onNode: (n) {
          final c = _extractCall(n);
          if (c == null) return;
          final isTarget = (c.receiver == null &&
                  (c.name == 'Icon' || c.name == 'TextStyle')) ||
              (c.receiver != null && c.name == 'copyWith');
          if (!isTarget) return;
          final colorArg = _findNamedArg(c.args, 'color');
          if (colorArg == null) return;
          final expr = colorArg.argumentExpression;
          if (expr is NullLiteral) return;
          if (allowNullBranch && _exprCanBeNull(expr)) return;
          _add(
            'AG-25',
            colorArg.offset,
            allowNullBranch
                ? 'Disableable `$controlName` must gate child `color:` on its enabled condition with a `null` branch so Material 3 dims it when disabled.'
                : 'Disableable `$controlName` must not hardcode `color:` on child Icon/TextStyle/copyWith; move color onto button `color:` or `style: *.styleFrom(...)` so Material 3 auto-dims when disabled.',
          );
        },
      ),
    );
  }

  bool _isStaticWidgetStateProp(AstNode expr) {
    final call = _extractCall(expr);
    if (call == null) return false;
    final isAll = (call.receiver == null &&
            (call.name == 'WidgetStatePropertyAll' ||
                call.name == 'MaterialStatePropertyAll')) ||
        ((call.receiver == 'WidgetStateProperty' ||
                call.receiver == 'MaterialStateProperty') &&
            call.name == 'all');
    if (!isAll) return false;
    if (call.args.arguments.isEmpty) return true;
    final arg = call.args.arguments.first;
    if (arg is NullLiteral) return false;
    if (arg.toSource() == 'BorderSide.none') return false;
    return true;
  }

  bool _isWidgetStateResolver(AstNode expr) {
    final call = _extractCall(expr);
    if (call == null) return false;
    return (call.receiver == 'WidgetStateProperty' ||
            call.receiver == 'MaterialStateProperty') &&
        (call.name == 'resolveWith' || call.name == 'fromMap');
  }

  bool _referencesDisabledWidgetState(AstNode expr) {
    var found = false;
    expr.accept(
      _ClosureVisitor(
        onNode: (n) {
          if (n is PrefixedIdentifier &&
              (n.prefix.name == 'WidgetState' ||
                  n.prefix.name == 'MaterialState') &&
              n.identifier.name == 'disabled') {
            found = true;
          } else if (n is PropertyAccess &&
              (n.target?.toSource() == 'WidgetState' ||
                  n.target?.toSource() == 'MaterialState') &&
              n.propertyName.name == 'disabled') {
            found = true;
          }
        },
      ),
    );
    return found;
  }

  void _checkThemeDisabledButtonStyles(
    AstNode node,
    String? recv,
    String name,
    ArgumentList args,
  ) {
    // AG-25(e): Theme files (`lib/ui/core/theme/**`) must never set static
    // `side:` borders in `*ButtonThemeData` / `*.styleFrom(side: ...)` or
    // `ButtonStyle(side: WidgetStatePropertyAll(...))`, and
    // `SegmentedButtonThemeData` `backgroundColor` resolvers must handle
    // `WidgetState.disabled`.
    const themeButtons = <String>{
      'OutlinedButton',
      'FilledButton',
      'ElevatedButton',
      'TextButton',
      'IconButton',
      'SegmentedButton',
    };
    if (name == 'styleFrom' && recv != null && themeButtons.contains(recv)) {
      final sideArg = _findNamedArg(args, 'side');
      if (sideArg != null &&
          sideArg.argumentExpression is! NullLiteral &&
          sideArg.argumentExpression.toSource() != 'BorderSide.none') {
        _add(
          'AG-25',
          sideArg.offset,
          'Theme `$recv.styleFrom(side: ...)` sets a static border that never dims when disabled; use `.copyWith(side: WidgetStateProperty.resolveWith(...))` handling `WidgetState.disabled`.',
        );
      }
      return;
    }

    if ((recv == null && name == 'ButtonStyle') || name == 'copyWith') {
      final sideArg = _findNamedArg(args, 'side');
      if (sideArg != null) {
        final sideExpr = sideArg.argumentExpression;
        if (_isStaticWidgetStateProp(sideExpr)) {
          _add(
            'AG-25',
            sideArg.offset,
            'Theme `ButtonStyle` must not use static `WidgetStatePropertyAll(BorderSide(...))` for `side:`; use `WidgetStateProperty.resolveWith` handling `WidgetState.disabled` so disabled borders dim.',
          );
        } else if (_isWidgetStateResolver(sideExpr) &&
            !_referencesDisabledWidgetState(sideExpr)) {
          _add(
            'AG-25',
            sideArg.offset,
            'Theme `ButtonStyle` `side:` resolver must handle `WidgetState.disabled` so disabled borders dim.',
          );
        }
      }
      return;
    }

    if (recv == null && name == 'SegmentedButtonThemeData') {
      args.accept(
        _ClosureVisitor(
          onNode: (n) {
            final c = _extractCall(n);
            if (c == null) return;
            if ((c.receiver == null && c.name == 'ButtonStyle') ||
                c.name == 'copyWith') {
              final bgArg = _findNamedArg(c.args, 'backgroundColor');
              if (bgArg == null) return;
              final bgExpr = bgArg.argumentExpression;
              if (bgExpr is NullLiteral) return;
              if (_isStaticWidgetStateProp(bgExpr) ||
                  (_isWidgetStateResolver(bgExpr) &&
                      !_referencesDisabledWidgetState(bgExpr))) {
                _add(
                  'AG-25',
                  bgArg.offset,
                  'Theme `SegmentedButtonThemeData` `backgroundColor:` must handle `WidgetState.disabled` via `WidgetStateProperty.resolveWith` so disabled segments dim.',
                );
              }
            } else if (c.receiver == 'SegmentedButton' &&
                c.name == 'styleFrom') {
              final bgArg = _findNamedArg(c.args, 'backgroundColor') ??
                  _findNamedArg(c.args, 'selectedBackgroundColor');
              if (bgArg != null && bgArg.argumentExpression is! NullLiteral) {
                _add(
                  'AG-25',
                  bgArg.offset,
                  'Theme `SegmentedButtonThemeData` must not use static `SegmentedButton.styleFrom(backgroundColor: ...)`; use `ButtonStyle(backgroundColor: WidgetStateProperty.resolveWith(...))` handling `WidgetState.disabled`.',
                );
              }
            }
          },
        ),
      );
    }
  }

  void _checkDisabledButtonColors(
    AstNode node,
    String? recv,
    String name,
    ArgumentList args,
  ) {
    if (isThemeDir) {
      _checkThemeDisabledButtonStyles(node, recv, name, args);
      return;
    }
    final isIconBtn = (recv == null && name == 'IconButton') ||
        (recv == 'IconButton' &&
            (name == 'filled' ||
                name == 'filledTonal' ||
                name == 'outlined'));
    final isTextBtn =
        (recv == null && name == 'TextButton') ||
            (recv == 'TextButton' && name == 'icon');
    final isOutlinedBtn =
        (recv == null && name == 'OutlinedButton') ||
            (recv == 'OutlinedButton' && name == 'icon');
    final isFilledBtn = (recv == null && name == 'FilledButton') ||
        (recv == 'FilledButton' &&
            (name == 'icon' || name == 'tonal' || name == 'tonalIcon'));
    final isElevatedBtn = (recv == null && name == 'ElevatedButton') ||
        (recv == 'ElevatedButton' && name == 'icon');

    if (isIconBtn || isTextBtn || isOutlinedBtn || isFilledBtn || isElevatedBtn) {
      final onPressed = _findNamedArg(args, 'onPressed');
      if (onPressed == null || !_exprCanBeNull(onPressed.argumentExpression)) {
        return;
      }
      final label = recv != null ? '$recv.$name' : name;
      for (final slot in const ['icon', 'label', 'child']) {
        final slotArg = _findNamedArg(args, slot);
        if (slotArg != null) {
          _checkChildColorArgs(
            slotArg.argumentExpression,
            allowNullBranch: false,
            controlName: label,
          );
        }
      }
      final styleArg = _findNamedArg(args, 'style');
      if (styleArg != null) {
        final styleCall = _extractCall(styleArg.argumentExpression);
        if (isTextBtn &&
            styleCall != null &&
            styleCall.receiver == 'TextButton' &&
            styleCall.name == 'styleFrom' &&
            _hasNamedArg(styleCall.args, 'iconColor') &&
            !_hasNamedArg(styleCall.args, 'disabledIconColor')) {
          _add(
            'AG-25',
            styleArg.offset,
            'Disableable `$label` using `TextButton.styleFrom(iconColor: ...)` must also set `disabledIconColor:` or use `foregroundColor:` so disabled icons dim properly.',
          );
        }
        if (isOutlinedBtn &&
            styleCall != null &&
            styleCall.receiver == 'OutlinedButton' &&
            styleCall.name == 'styleFrom' &&
            !_hasNamedArg(styleCall.args, 'disabledForegroundColor')) {
          final sideArg = _findNamedArg(styleCall.args, 'side');
          if (sideArg != null && !_exprCanBeNull(sideArg.argumentExpression)) {
            _add(
              'AG-25',
              sideArg.offset,
              'Disableable `$label` must not pass a static `side: BorderSide(...)` in `OutlinedButton.styleFrom(...)`; gate `side:` with a `null` branch on the same condition as `onPressed` so disabled borders dim.',
            );
          }
        }
      }
      return;
    }

    // AG-25(c): Disableable PopupMenuItem
    if (recv == null && name == 'PopupMenuItem') {
      final enabledArg = _findNamedArg(args, 'enabled');
      if (enabledArg == null) return;
      final enExpr = enabledArg.argumentExpression;
      if (enExpr is BooleanLiteral && enExpr.value == true) return;
      final childArg = _findNamedArg(args, 'child');
      if (childArg == null) return;
      childArg.argumentExpression.accept(
        _ClosureVisitor(
          onNode: (n) {
            final c = _extractCall(n);
            if (c != null && c.receiver == null && c.name == 'ListTile') {
              _add(
                'AG-25',
                n.offset,
                'Disableable `PopupMenuItem` must not wrap `ListTile` (whose text ignores disabled opacity); use a `Row` with `Icon` + `Text` so Material 3 dims cleanly.',
              );
            }
          },
        ),
      );
      _checkChildColorArgs(
        childArg.argumentExpression,
        allowNullBranch: true,
        controlName: 'PopupMenuItem',
      );
      return;
    }

    // AG-25(d): Disableable ActionChip / ChoiceChip / FilterChip / InputChip
    if (recv == null &&
        (name == 'ActionChip' ||
            name == 'ChoiceChip' ||
            name == 'FilterChip' ||
            name == 'InputChip')) {
      final cb =
          _findNamedArg(args, 'onPressed') ?? _findNamedArg(args, 'onSelected');
      if (cb == null || !_exprCanBeNull(cb.argumentExpression)) return;
      for (final slot in const ['avatar', 'label']) {
        final slotArg = _findNamedArg(args, slot);
        if (slotArg != null) {
          _checkChildColorArgs(
            slotArg.argumentExpression,
            allowNullBranch: true,
            controlName: name,
          );
        }
      }
    }
  }

  bool _containsNumericLiteral(AstNode expr, double target) => switch (expr) {
        IntegerLiteral() => expr.value?.toDouble() == target,
        DoubleLiteral() => expr.value == target,
        ParenthesizedExpression() =>
          _containsNumericLiteral(expr.expression, target),
        ConditionalExpression() =>
          _containsNumericLiteral(expr.thenExpression, target) ||
              _containsNumericLiteral(expr.elseExpression, target),
        _ => false,
      };
}

class _DirectChildVisitor extends GeneralizingAstVisitor<void> {
  _DirectChildVisitor(this.onChild);
  final void Function(AstNode node) onChild;

  @override
  void visitNode(AstNode node) {
    onChild(node);
  }
}

class _TestFileAstChecker extends RecursiveAstVisitor<void> {
  _TestFileAstChecker({
    required this.path,
    required this.lineInfo,
    required this.violations,
  }) : isStrictSchemaDir = path.startsWith('test/data/') ||
            path.startsWith('test/security/') ||
            path.startsWith('test/domain/');

  final String path;
  final LineInfo lineInfo;
  final List<GuardViolation> violations;
  final bool isStrictSchemaDir;

  int _line(int offset) => lineInfo.getLocation(offset).lineNumber;

  void _add(String ruleId, int offset, String message) {
    violations.add(
      GuardViolation(
        ruleId: ruleId,
        filePath: path,
        line: _line(offset),
        message: message,
      ),
    );
  }

  @override
  void visitIfStatement(IfStatement node) {
    // AG-12: Ban `if (...evaluate().isNotEmpty) { ... expect(...) }`
    final condSrc = node.expression.toSource();
    if (condSrc.contains('.evaluate().isNotEmpty')) {
      var hasExpect = false;
      node.thenStatement.accept(
        _ClosureVisitor(
          onNode: (n) {
            if (n is MethodInvocation &&
                n.target == null &&
                n.methodName.name == 'expect') {
              hasExpect = true;
            }
          },
        ),
      );
      if (hasExpect) {
        _add(
          'AG-12',
          node.offset,
          'Conditional assertion `if (...evaluate().isNotEmpty) { expect(...) }` silently masks false greens; assert finder presence unconditionally.',
        );
      }
    }
    super.visitIfStatement(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    _checkCall(node);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    _checkCall(node);
    super.visitMethodInvocation(node);
  }

  void _checkCall(AstNode node) {
    final call = _extractCall(node);
    if (call == null) return;
    final recv = call.receiver;
    final name = call.name;
    final args = call.args;

    if (_vaultPrefMethods.contains(name) &&
        recv != null &&
        _vaultTargetNames.any((t) => recv.contains(t))) {
      _add(
        'AG-10',
        node.offset,
        'Tests must not reference removed SecureVaultService preference APIs; use UiPreferencesStore.',
      );
    }

    if (recv == null &&
        name == 'JobProgressDialog' &&
        _hasNamedArg(args, 'progressStream')) {
      _add(
        'AG-17',
        node.offset,
        'Tests must construct JobProgressDialog with `startJob:` factory.',
      );
    }

    if (isStrictSchemaDir &&
        recv == null &&
        name == 'EmbeddedDemoTrueNasServer') {
      _add(
        'AG-21',
        node.offset,
        'Bare EmbeddedDemoTrueNasServer() is forbidden in data/security/domain tests; use createStrictDemoServer() so every RPC is validated against official 25.10.7 / 27.0.0 schemas.',
      );
    }
  }
}

/// Exposes single-file AST linting for unit tests verifying AG-01..AG-27 rules
/// against synthetic regressions without spawning a subprocess.
List<GuardViolation> checkLibSourceForTesting({
  required String path,
  required String content,
}) {
  final violations = <GuardViolation>[];
  final parsed = parseString(
    content: content,
    path: path,
    throwIfDiagnostics: false,
  );
  parsed.unit.accept(
    _LibFileAstChecker(
      path: normalizePath(path),
      lineInfo: parsed.lineInfo,
      violations: violations,
    ),
  );
  return violations;
}

/// Checks mutation runner source text for AG-12(b) (`Compilation failed` must
/// never be treated as a genuine mutant kill).
void checkMutationRunnerSource(
  String content,
  List<GuardViolation> violations, {
  String filePath = 'tool/mutation_test/run_mutations.dart',
}) {
  final parsedMut = parseString(
    content: content,
    path: filePath,
    throwIfDiagnostics: false,
  );
  parsedMut.unit.accept(
    _ClosureVisitor(
      onNode: (n) {
        if (n is FunctionDeclaration && n.name.lexeme == 'isGenuineTestFailure') {
          if (n.functionExpression.body.toSource().contains('Compilation failed')) {
            violations.add(
              GuardViolation(
                ruleId: 'AG-12',
                filePath: filePath,
                line: parsedMut.lineInfo.getLocation(n.offset).lineNumber,
                message:
                    'Mutation runner must NEVER count `Compilation failed` as a genuine mutant kill.',
              ),
            );
          }
        } else if (n is VariableDeclaration &&
            n.name.lexeme == 'isGenuineTestFailure') {
          if (n.initializer?.toSource().contains('Compilation failed') ?? false) {
            violations.add(
              GuardViolation(
                ruleId: 'AG-12',
                filePath: filePath,
                line: parsedMut.lineInfo.getLocation(n.offset).lineNumber,
                message:
                    'Mutation runner must NEVER count `Compilation failed` as a genuine mutant kill.',
              ),
            );
          }
        }
      },
    ),
  );
}

void main() {
  final violations = <GuardViolation>[];

  final libFiles = listDartFiles('lib');
  final testFiles = listDartFiles('test');

  if (libFiles.isEmpty) {
    stderr.writeln(
      'ERROR: Run tool/arch_guard/check_architecture.dart from repo root.',
    );
    exit(2);
  }

  final fileLocByPath = <String, int>{};
  final partsByLibraryMain = <String, List<String>>{};
  final parsedLibUnits = <String, CompilationUnit>{};

  for (final file in libFiles) {
    final path = normalizePath(file.path);
    final raw = file.readAsStringSync();
    final loc = countLoc(raw);
    fileLocByPath[path] = loc;

    final isGeneratedL10n = path.startsWith('lib/l10n/generated/');

    // AG-01(a): Single hand-written file hard ceiling <= 900 LOC
    if (!isGeneratedL10n && loc > kSingleFileLocLimit) {
      violations.add(
        GuardViolation(
          ruleId: 'AG-01',
          filePath: path,
          line: loc,
          message:
              'File has $loc LOC (hard limit is $kSingleFileLocLimit LOC; split into cohesive collaborators).',
        ),
      );
    }

    final parsed = parseString(
      content: raw,
      path: file.absolute.path,
      throwIfDiagnostics: false,
    );
    final unit = parsed.unit;
    parsedLibUnits[path] = unit;

    // Collect `part` & `part of` library cluster memberships from AST directives
    if (!isGeneratedL10n) {
      for (final d in unit.directives) {
        if (d is PartOfDirective && d.uri?.stringValue != null) {
          final mainPath = _resolveRelativePath(path, d.uri!.stringValue!);
          final list = partsByLibraryMain.putIfAbsent(mainPath, () => <String>[]);
          if (!list.contains(path)) list.add(path);
        } else if (d is PartDirective && d.uri.stringValue != null) {
          final partPath = _resolveRelativePath(path, d.uri.stringValue!);
          final list = partsByLibraryMain.putIfAbsent(path, () => <String>[]);
          if (!list.contains(partPath)) list.add(partPath);
        }
      }
    }

    unit.accept(
      _LibFileAstChecker(
        path: path,
        lineInfo: parsed.lineInfo,
        violations: violations,
      ),
    );
  }

  // AG-01(b): Combined library cluster (main + all part of files) <= 1,200 LOC
  for (final entry in partsByLibraryMain.entries) {
    final mainPath = entry.key;
    final parts = entry.value;
    final totalLoc = (fileLocByPath[mainPath] ?? 0) +
        parts.fold<int>(0, (sum, p) => sum + (fileLocByPath[p] ?? 0));
    if (totalLoc > kLibraryClusterLocLimit) {
      violations.add(
        GuardViolation(
          ruleId: 'AG-01',
          filePath: mainPath,
          line: 1,
          message:
              'Library cluster ($mainPath + ${parts.length} part file(s)) has $totalLoc combined LOC (hard limit is $kLibraryClusterLocLimit LOC; dissolve `part of` slicing into standalone collaborator libraries).',
        ),
      );
    }
  }

  // AG-16: Shared Desktop/Mobile flow coordinators parity gate
  _checkSharedCoordinatorsParity(violations);

  // Scan test/ via AST for AG-10, AG-12, AG-17, AG-21
  for (final file in testFiles) {
    final path = normalizePath(file.path);
    final raw = file.readAsStringSync();
    final parsed = parseString(
      content: raw,
      path: file.absolute.path,
      throwIfDiagnostics: false,
    );
    parsed.unit.accept(
      _TestFileAstChecker(
        path: path,
        lineInfo: parsed.lineInfo,
        violations: violations,
      ),
    );
  }

  // AG-12(b): Verify mutation runner refuses Compilation failed as a mutant kill
  final mutFile = File('tool/mutation_test/run_mutations.dart');
  if (mutFile.existsSync()) {
    checkMutationRunnerSource(mutFile.readAsStringSync(), violations);
  }

  // AG-11: ARB Semantic Integrity, ICU Placeholder Parity, Duplicate/Hash/Orphan Guard
  checkArbIntegrityAndReuse(
    libFiles,
    violations,
    parsedLibUnits: parsedLibUnits,
  );

  final checkedCount = libFiles
      .where((f) => !normalizePath(f.path).startsWith('lib/l10n/generated/'))
      .length;
  if (violations.isEmpty) {
    stdout.writeln(
      'PASS: PoolDeck AST Architecture Guardrail Gate (AG-01..AG-27) — '
      '$checkedCount hand-written lib/*.dart files + ${testFiles.length} test files verified, 0 violations, 0 allowlists.',
    );
    exit(0);
  }

  stderr.writeln(
    'FAIL: PoolDeck AST Architecture Guardrail Gate found ${violations.length} violation(s):',
  );
  for (final v in violations) {
    stderr.writeln('  $v');
  }
  exit(1);
}

void _checkSharedCoordinatorsParity(List<GuardViolation> violations) {
  const requiredCoordinators = [
    'lib/ui/core/controllers/onboarding_flow_coordinator.dart',
    'lib/ui/core/controllers/dashboard_action_coordinator.dart',
    'lib/ui/core/controllers/spaces_action_coordinator.dart',
  ];
  for (final relPath in requiredCoordinators) {
    if (!File(relPath).existsSync()) {
      violations.add(
        GuardViolation(
          ruleId: 'AG-16',
          filePath: relPath,
          line: 1,
          message: 'Missing required shared Desktop/Mobile coordinator file.',
        ),
      );
    }
  }

  const onboardingPages = [
    'lib/ui/desktop/desktop_onboarding_page.dart',
    'lib/ui/mobile/mobile_onboarding_page.dart',
  ];
  for (final relPath in onboardingPages) {
    final f = File(relPath);
    if (!f.existsSync()) continue;
    final parsed = parseString(
      content: f.readAsStringSync(),
      path: f.absolute.path,
      throwIfDiagnostics: false,
    );
    parsed.unit.accept(
      _ClosureVisitor(
        onNode: (n) {
          if (n is MethodDeclaration &&
              (n.name.lexeme == '_handlePendingTwoFactor' ||
                  n.name.lexeme == '_handlePendingChallenge')) {
            violations.add(
              GuardViolation(
                ruleId: 'AG-16',
                filePath: relPath,
                line: parsed.lineInfo.getLocation(n.offset).lineNumber,
                message:
                    'Duplicated auth-challenge flow in onboarding page; delegate to OnboardingFlowCoordinator.',
              ),
            );
          }
        },
      ),
    );
  }
}

Set<String> _extractIcuPlaceholders(String template) {
  final out = <String>{};
  var depth = 0;
  final nameRe = RegExp(r'^\{([a-zA-Z_][a-zA-Z0-9_]*)');
  for (var i = 0; i < template.length; i++) {
    final ch = template[i];
    if (ch == '{') {
      if (depth == 0) {
        final m = nameRe.firstMatch(template.substring(i));
        if (m != null) out.add(m.group(1)!);
      }
      depth++;
    } else if (ch == '}') {
      if (depth > 0) depth--;
    }
  }
  return out;
}

final RegExp _underscoreHashSuffixKeyRegex = RegExp(
  r'_[0-9a-f]{4,6}$',
  caseSensitive: false,
);
final RegExp _lowerHexOnlyRegex = RegExp(r'^[0-9a-f]+$');
final RegExp _lowerHexLetterRegex = RegExp(r'[a-f]');

/// Returns true if [key] carries either:
/// 1. An underscore-separated 4-6 char hex hash suffix (`_<hex>`, case-insensitive), or
/// 2. A camelCase 4-6 char lowercase hex codemod collision suffix immediately
///    appended to another existing ARB key (`<existingKey><hex>`) containing at
///    least one hex letter `[a-f]` (excluding legitimate pure-digit suffixes
///    such as `opsDaily0300`).
bool isForbiddenHashSuffixedArbKey(String key, Set<String> allKeys) {
  if (key.isEmpty || key.startsWith('@')) return false;
  if (_underscoreHashSuffixKeyRegex.hasMatch(key)) return true;
  for (var suffixLen = 4; suffixLen <= 6; suffixLen++) {
    if (key.length <= suffixLen) continue;
    final base = key.substring(0, key.length - suffixLen);
    if (!allKeys.contains(base)) continue;
    final suffix = key.substring(key.length - suffixLen);
    if (_lowerHexOnlyRegex.hasMatch(suffix) &&
        _lowerHexLetterRegex.hasMatch(suffix)) {
      return true;
    }
  }
  return false;
}

void checkArbIntegrityAndReuse(
  List<File> libFiles,
  List<GuardViolation> violations, {
  File? enFile,
  File? zhFile,
  Map<String, CompilationUnit>? parsedLibUnits,
}) {
  final resolvedEnFile = enFile ?? File('lib/l10n/app_en.arb');
  final resolvedZhFile = zhFile ?? File('lib/l10n/app_zh.arb');
  if (!resolvedEnFile.existsSync() || !resolvedZhFile.existsSync()) {
    violations.add(
      const GuardViolation(
        ruleId: 'AG-11',
        filePath: 'lib/l10n/',
        line: 1,
        message: 'Missing lib/l10n/app_en.arb or lib/l10n/app_zh.arb.',
      ),
    );
    return;
  }

  final enMap = jsonDecode(resolvedEnFile.readAsStringSync()) as Map<String, dynamic>;
  final zhMap = jsonDecode(resolvedZhFile.readAsStringSync()) as Map<String, dynamic>;
  final enKeys = enMap.keys.where((k) => !k.startsWith('@')).toSet();
  final zhKeys = zhMap.keys.where((k) => !k.startsWith('@')).toSet();

  for (final k in enKeys.difference(zhKeys)) {
    violations.add(
      GuardViolation(
        ruleId: 'AG-11',
        filePath: 'lib/l10n/app_zh.arb',
        line: 1,
        message: 'Missing Chinese translation for key "$k".',
      ),
    );
  }
  for (final k in zhKeys.difference(enKeys)) {
    violations.add(
      GuardViolation(
        ruleId: 'AG-11',
        filePath: 'lib/l10n/app_en.arb',
        line: 1,
        message: 'Orphan Chinese key "$k" missing from app_en.arb.',
      ),
    );
  }

  final rawDollarRegex = RegExp(r'\$[a-zA-Z_{]');
  const genericStatusWords = <String>{
    'enabled', 'disabled', 'off', 'on', 'active',
    'none', 'locked', 'paused', 'default', 'auto',
  };
  const domainSpecificZhMarkers = <String>[
    '定时任务', '存储桶', '自检', '匿名', '脚本', '复制任务', '启动环境',
    '认证器', '成员', '快照', '接口', '容器', '未配置', '暂无',
  ];

  final guardedKeys = <String>{};
  final pairRegistry = <String, List<String>>{};
  final commonKeys = enKeys.intersection(zhKeys);
  final allArbKeys = enKeys.union(zhKeys);

  for (final k in allArbKeys) {
    if (isForbiddenHashSuffixedArbKey(k, allArbKeys)) {
      violations.add(
        GuardViolation(
          ruleId: 'AG-11',
          filePath: enKeys.contains(k) ? 'lib/l10n/app_en.arb' : 'lib/l10n/app_zh.arb',
          line: 1,
          message: 'Hash-suffixed ARB key "$k" is forbidden; use a semantic key name.',
        ),
      );
    }
  }

  for (final k in commonKeys) {
    final ev = enMap[k].toString();
    final zv = zhMap[k].toString();
    if (k != 'langOptionChinese' && _cjkRegex.hasMatch(ev)) {
      violations.add(
        GuardViolation(
          ruleId: 'AG-11',
          filePath: 'lib/l10n/app_en.arb',
          line: 1,
          message: 'English ARB key "$k" contains CJK characters: "$ev".',
        ),
      );
    }
    if (rawDollarRegex.hasMatch(ev) || rawDollarRegex.hasMatch(zv)) {
      violations.add(
        GuardViolation(
          ruleId: 'AG-11',
          filePath: 'lib/l10n/',
          line: 1,
          message: 'ARB key "$k" contains unescaped Dart \$var interpolation.',
        ),
      );
    }

    final enPlaceholders = _extractIcuPlaceholders(ev);
    final zhPlaceholders = _extractIcuPlaceholders(zv);
    if (enPlaceholders.length != zhPlaceholders.length ||
        !enPlaceholders.containsAll(zhPlaceholders)) {
      violations.add(
        GuardViolation(
          ruleId: 'AG-11',
          filePath: 'lib/l10n/app_zh.arb',
          line: 1,
          message:
              'Asymmetric ICU placeholders for "$k": EN=$enPlaceholders vs ZH=$zhPlaceholders.',
        ),
      );
    }

    pairRegistry.putIfAbsent('$ev\u0000$zv', () => <String>[]).add(k);

    if (genericStatusWords.contains(ev.trim().toLowerCase()) &&
        domainSpecificZhMarkers.any(zv.contains)) {
      guardedKeys.add(k);
    }
  }

  for (final entry in pairRegistry.entries) {
    if (entry.value.length > 1) {
      violations.add(
        GuardViolation(
          ruleId: 'AG-11',
          filePath: 'lib/l10n/app_en.arb',
          line: 1,
          message:
              'Duplicate (EN, ZH) ARB entries share identical copy: ${entry.value.join(", ")}.',
        ),
      );
    }
  }

  // Scan AST identifiers & property accesses across lib/ for ARB usage
  final usedIdents = <String>{};
  final keyFiles = <String, Set<String>>{
    for (final k in guardedKeys) k: <String>{},
  };

  for (final file in libFiles) {
    final path = normalizePath(file.path);
    if (path.startsWith('lib/l10n/generated/') ||
        path.startsWith('lib/domain/models/l10n_keys/')) {
      continue;
    }
    final unit = parsedLibUnits?[path] ??
        parseString(
          content: file.readAsStringSync(),
          path: file.absolute.path,
          throwIfDiagnostics: false,
        ).unit;
    final checkReuse = !path.startsWith('lib/ui/core/l10n/');
    unit.accept(
      _ClosureVisitor(
        onNode: (n) {
          if (n is SimpleIdentifier) {
            usedIdents.add(n.name);
          } else if (n is SimpleStringLiteral &&
              commonKeys.contains(n.value)) {
            usedIdents.add(n.value);
          }
          if (checkReuse) {
            String? prop;
            if (n is PropertyAccess) {
              prop = n.propertyName.name;
            } else if (n is PrefixedIdentifier) {
              prop = n.identifier.name;
            } else if (n is MethodInvocation && n.target != null) {
              prop = n.methodName.name;
            }
            if (prop != null && keyFiles.containsKey(prop)) {
              keyFiles[prop]!.add(path);
            }
          }
        },
      ),
    );
  }

  for (final k in commonKeys) {
    if (!usedIdents.contains(k)) {
      violations.add(
        GuardViolation(
          ruleId: 'AG-11',
          filePath: 'lib/l10n/app_en.arb',
          line: 1,
          message: 'Unused dead ARB key "$k" has zero references in lib/.',
        ),
      );
    }
  }

  for (final entry in keyFiles.entries) {
    if (entry.value.length > 1) {
      final k = entry.key;
      violations.add(
        GuardViolation(
          ruleId: 'AG-11',
          filePath: 'lib/l10n/app_zh.arb',
          line: 1,
          message:
              'Domain-specific ZH ("${zhMap[k]}") on generic EN ("${enMap[k]}") key "$k" '
              'is reused across ${entry.value.length} files (${entry.value.join(", ")}); '
              'use a canonical neutral status key (e.g. statusEnabled/statusOff/auditCheckNone) instead.',
        ),
      );
    }
  }
}
