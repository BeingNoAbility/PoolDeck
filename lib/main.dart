import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
  // Keep decoded image caches bounded so Desktop & Mobile memory stays lean
  // even after inspecting high-resolution NAS photos in the File Browser.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 32 << 20; // 32 MiB
  PaintingBinding.instance.imageCache.maximumSize = 120;
  runApp(const PoolDeckApp());
}
