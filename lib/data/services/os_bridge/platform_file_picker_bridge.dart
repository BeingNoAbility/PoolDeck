import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

/// Platform-agnostic descriptor for a file chosen by the user via a native
/// desktop file picker.
class PickedNativeFile {
  const PickedNativeFile({
    required this.name,
    required this.path,
    required this.length,
    required Future<Uint8List> Function() readBytes,
  }) : _readBytesFn = readBytes;

  final String name;
  final String path;
  final int length;
  final Future<Uint8List> Function() _readBytesFn;

  Future<Uint8List> readAsBytes() => _readBytesFn();
}

/// Injectable file picker bridge decoupling UI flows from native OS file
/// dialogs so tests never rely on `WidgetsBinding.runtimeType` reflection.
abstract interface class PlatformFilePickerBridge {
  Future<({bool usedNative, String? path})> pickSaveLocation({
    required String suggestedName,
    String? initialDirectory,
    String? confirmButtonText,
  });

  Future<({bool usedNative, PickedNativeFile? file})> pickOpenFile({
    String? typeGroupLabel,
    List<String> allowedExtensions = const [],
    String? confirmButtonText,
  });
}

/// Default production bridge backed by `package:file_selector`.
/// Gracefully reports `usedNative: false` when the platform plugin is
/// unavailable (e.g., headless Linux or widget tests without mock channels).
class NativePlatformFilePickerBridge implements PlatformFilePickerBridge {
  const NativePlatformFilePickerBridge();

  @override
  Future<({bool usedNative, String? path})> pickSaveLocation({
    required String suggestedName,
    String? initialDirectory,
    String? confirmButtonText,
  }) async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return (usedNative: false, path: null);
    }
    try {
      final location = await getSaveLocation(
        suggestedName: suggestedName,
        initialDirectory:
            (initialDirectory != null && initialDirectory.isNotEmpty)
                ? initialDirectory
                : null,
        confirmButtonText: confirmButtonText,
      );
      return (usedNative: true, path: location?.path);
    } on MissingPluginException {
      return (usedNative: false, path: null);
    } on UnimplementedError {
      return (usedNative: false, path: null);
    } catch (_) {
      return (usedNative: false, path: null);
    }
  }

  @override
  Future<({bool usedNative, PickedNativeFile? file})> pickOpenFile({
    String? typeGroupLabel,
    List<String> allowedExtensions = const [],
    String? confirmButtonText,
  }) async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return (usedNative: false, file: null);
    }
    try {
      final groups = allowedExtensions.isNotEmpty
          ? [
              XTypeGroup(
                label: typeGroupLabel,
                extensions: allowedExtensions,
              ),
            ]
          : const <XTypeGroup>[];
      final picked = await openFile(
        acceptedTypeGroups: groups,
        confirmButtonText: confirmButtonText,
      );
      if (picked == null) {
        return (usedNative: true, file: null);
      }
      final len = await picked.length();
      return (
        usedNative: true,
        file: PickedNativeFile(
          name: picked.name,
          path: picked.path,
          length: len,
          readBytes: picked.readAsBytes,
        ),
      );
    } on MissingPluginException {
      return (usedNative: false, file: null);
    } on UnimplementedError {
      return (usedNative: false, file: null);
    } catch (_) {
      return (usedNative: false, file: null);
    }
  }
}

/// Deterministic fallback bridge for integration tests that exercise the
/// in-app manual path dialog without triggering OS native modal windows.
class ManualPathFallbackFilePickerBridge implements PlatformFilePickerBridge {
  const ManualPathFallbackFilePickerBridge();

  @override
  Future<({bool usedNative, String? path})> pickSaveLocation({
    required String suggestedName,
    String? initialDirectory,
    String? confirmButtonText,
  }) async =>
      (usedNative: false, path: null);

  @override
  Future<({bool usedNative, PickedNativeFile? file})> pickOpenFile({
    String? typeGroupLabel,
    List<String> allowedExtensions = const [],
    String? confirmButtonText,
  }) async =>
      (usedNative: false, file: null);
}
