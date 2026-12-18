import 'dart:async';
import 'dart:developer';
import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

import '../models/foot_reading.dart';

/// Records one session of readings to its own CSV file, in real time.
///
/// The file is created as soon as the recorder is constructed. Rows are
/// buffered in memory and appended to disk every [flushInterval], so the
/// file on disk is never more than that far behind the live data, and data
/// already written survives a crash or app kill.
class CsvSessionRecorder {
  CsvSessionRecorder({
    this.flushInterval = const Duration(milliseconds: 500),
  }) {
    _pending = _open();
    _timer = Timer.periodic(flushInterval, (_) => _flush());
  }

  static const _header = 'timestamp,x,y,z,foot\n';

  final Duration flushInterval;

  final _buffer = StringBuffer();
  late Future<void> _pending;
  Timer? _timer;
  File? _file;
  bool _closed = false;
  int _rowCount = 0;

  /// The session's CSV file, or null until it has been created.
  File? get file => _file;

  /// Number of rows recorded so far (excluding the header).
  int get rowCount => _rowCount;

  Future<void> _open() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final stamp = DateFormat('yyyy-MM-dd HH.mm.ss').format(DateTime.now());
      final file = File('${directory.path}/session $stamp.csv');
      await file.writeAsString(_header, flush: true);
      _file = file;
      log('CSV session started: ${file.path}');
    } catch (e, st) {
      log('Could not create CSV session file', error: e, stackTrace: st);
    }
  }

  /// Queues one reading. It reaches the file on the next flush.
  void add(FootReading reading, {required String foot}) {
    if (_closed) return;
    _buffer
      ..write(reading.timestamp.toIso8601String())
      ..write(',')
      ..write(reading.x)
      ..write(',')
      ..write(reading.y)
      ..write(',')
      ..write(reading.z)
      ..write(',')
      ..write(foot)
      ..write('\n');
    _rowCount++;
  }

  /// Appends buffered rows to the file. Writes are chained so they never
  /// overlap and always land in order.
  Future<void> _flush() {
    if (_buffer.isEmpty) return _pending;
    final chunk = _buffer.toString();
    _buffer.clear();
    return _pending = _pending.then((_) async {
      final file = _file;
      if (file == null) return;
      try {
        await file.writeAsString(chunk, mode: FileMode.append, flush: true);
      } catch (e, st) {
        log('CSV write failed', error: e, stackTrace: st);
      }
    });
  }

  /// Stops the timer and writes any remaining rows.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    await _flush();
    log('CSV session closed: ${_file?.path} ($_rowCount rows)');
  }
}
