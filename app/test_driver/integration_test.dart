import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

/// Saves real simulator screenshots (with the status bar) into ./screenshots.
Future<void> main() => integrationDriver(
      onScreenshot: (String name, List<int> bytes, [Map<String, Object?>? args]) async {
        final dir = Directory('screenshots')..createSync(recursive: true);
        final udid = Platform.environment['SIM_UDID'] ?? 'booted';
        final r = await Process.run('xcrun', ['simctl', 'io', udid, 'screenshot', '${dir.path}/$name.png']);
        if (r.exitCode != 0) File('${dir.path}/$name.png').writeAsBytesSync(bytes);
        return true;
      },
    );
