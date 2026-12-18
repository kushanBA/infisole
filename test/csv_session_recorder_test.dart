import 'dart:io';

import 'package:csv/csv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:infisole/models/foot_reading.dart';
import 'package:infisole/utils/csv_saver.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// Points getApplicationDocumentsDirectory() at a temp folder.
class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.path);
  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

FootReading _reading(double v) =>
    FootReading(x: v, y: v + 1, z: v + 2, timestamp: DateTime(2026, 1, 1));

List<File> _csvFiles(Directory dir) => dir
    .listSync()
    .whereType<File>()
    .where((f) => f.path.endsWith('.csv'))
    .toList();

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('csv_recorder_test');
    PathProviderPlatform.instance = _FakePathProvider(tempDir.path);
  });

  tearDown(() => tempDir.deleteSync(recursive: true));

  test('one session writes one file with header and all rows', () async {
    final recorder = CsvSessionRecorder();
    for (var i = 0; i < 5; i++) {
      recorder.add(_reading(i.toDouble()), foot: 'right');
    }
    await recorder.close();

    final files = _csvFiles(tempDir);
    expect(files, hasLength(1));

    final rows = csv.decode(files.single.readAsStringSync())
        .where((r) => r.isNotEmpty)
        .toList();
    expect(rows.first, ['timestamp', 'x', 'y', 'z', 'foot']);
    expect(rows, hasLength(6));
    // csv 8 decodes every cell as a String.
    expect(rows[3].sublist(1), ['2.0', '3.0', '4.0', 'right']);
    expect(recorder.rowCount, 5);
  });

  test('rows reach the file while the session is still running', () async {
    final recorder = CsvSessionRecorder(
      flushInterval: const Duration(milliseconds: 50),
    );
    recorder.add(_reading(1), foot: 'left');
    recorder.add(_reading(2), foot: 'left');

    // Wait for at least one periodic flush, without closing.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final lines = recorder.file!.readAsLinesSync()
        .where((l) => l.isNotEmpty)
        .toList();
    expect(lines, hasLength(3)); // header + 2 rows

    await recorder.close();
  });

  test('adding after close is ignored', () async {
    final recorder = CsvSessionRecorder();
    recorder.add(_reading(1), foot: 'right');
    await recorder.close();
    recorder.add(_reading(2), foot: 'right');

    final lines = recorder.file!.readAsLinesSync()
        .where((l) => l.isNotEmpty)
        .toList();
    expect(lines, hasLength(2));
  });
}
