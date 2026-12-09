import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  final outDir = Platform.environment['SCREENSHOT_DIR'] ?? '';
  await integrationDriver(
    onScreenshot: (
      String screenshotName,
      List<int> screenshotBytes, [
      Map<String, Object?>? args,
    ]) async {
      if (outDir.isEmpty) return true;
      final dir = Directory(outDir);
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final file = File('$outDir${Platform.pathSeparator}$screenshotName.png');
      await file.writeAsBytes(screenshotBytes, flush: true);
      return true;
    },
  );
}
