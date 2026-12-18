import 'dart:io';

import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:infisole/models/foot_reading.dart';
import 'package:infisole/utils/csv_saver.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Lists every saved CSV file in the app documents folder, newest first.
/// Tapping a file opens it in [CsvViewerScreen].
class CsvFilesScreen extends StatefulWidget {
  const CsvFilesScreen({super.key, this.recordingPath});

  /// Path of the file the current session is still writing, if any.
  final String? recordingPath;

  @override
  State<CsvFilesScreen> createState() => _CsvFilesScreenState();
}

class _CsvFilesScreenState extends State<CsvFilesScreen> {
  late Future<List<File>> _files = _loadFiles();

  static Future<List<File>> _loadFiles() async {
    final directory = await getApplicationDocumentsDirectory();
    final files =
        directory
            .listSync()
            .whereType<File>()
            .where((f) => f.path.toLowerCase().endsWith('.csv'))
            .toList()
          ..sort(
            (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
          );
    return files;
  }

  void _refresh() => setState(() {
    _files = _loadFiles();
  });

  /// Asks for confirmation, then deletes [file] and refreshes the list.
  Future<void> _confirmDelete(File file) async {
    final name = file.uri.pathSegments.last;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.delete_outline),
        title: const Text('Delete file?'),
        content: Text('"$name" will be permanently deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await file.delete();
      if (!mounted) return;
      _refresh();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Deleted $name')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not delete $name: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Saved CSV files'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _refresh,
          ),
        ],
      ),
      body: FutureBuilder<List<File>>(
        future: _files,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Text('Could not list files: ${snapshot.error}'),
            );
          }
          final files = snapshot.data!;
          if (files.isEmpty) {
            return const Center(child: Text('No CSV files saved yet'));
          }
          return RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView.separated(
              itemCount: files.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) => _fileTile(context, files[i]),
            ),
          );
        },
      ),
    );
  }

  Widget _fileTile(BuildContext context, File file) {
    final name = file.uri.pathSegments.last;
    final stat = file.statSync();
    final modified = DateFormat('yyyy-MM-dd HH:mm:ss').format(stat.modified);
    final recording = file.path == widget.recordingPath;

    return ListTile(
      leading: const Icon(Icons.description_outlined),
      title: Text(name),
      subtitle: Text('$modified · ${_formatSize(stat.size)}'),
      trailing: recording
          ? const Chip(
              label: Text('Recording'),
              visualDensity: VisualDensity.compact,
            )
          : const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => CsvViewerScreen(file: file))),
      // The file still being recorded can't be deleted.
      onLongPress: recording ? null : () => _confirmDelete(file),
    );
  }

  static String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

/// Shows the contents of one CSV file as a table.
class CsvViewerScreen extends StatefulWidget {
  const CsvViewerScreen({super.key, required this.file});

  final File file;

  @override
  State<CsvViewerScreen> createState() => _CsvViewerScreenState();
}

class _CsvViewerScreenState extends State<CsvViewerScreen> {
  late Future<List<List<dynamic>>> _rows = _load();
  late ShareParams params;

  Future<List<List<dynamic>>> _load() async {
    final content = await widget.file.readAsString();
    params = ShareParams(
      text: 'infisole csv',
      files: [XFile(widget.file.path)],
    );
    return csv.decode(content).where((r) => r.isNotEmpty).toList();
  }

  @override
  void initState() {
    // TODO: implement initState
    super.initState();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.file.uri.pathSegments.last),
        actions: [
          IconButton(
            tooltip: 'Reload',
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() {
              _rows = _load();
            }),
          ),
          IconButton(
            onPressed: () {
              SharePlus.instance.share(params);
            },
            icon: Icon(Icons.share),
          ),
        ],
      ),
      body: FutureBuilder<List<List<dynamic>>>(
        future: _rows,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Text('Could not read file: ${snapshot.error}'),
            );
          }
          final rows = snapshot.data!;
          if (rows.isEmpty) {
            return const Center(child: Text('File is empty'));
          }
          final header = rows.first;
          final body = rows.skip(1).toList();

          return Column(
            children: [
              Container(
                color: theme.colorScheme.surfaceContainerHighest,
                child: _row(header, theme.textTheme.labelLarge),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  '${body.length} rows',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: body.length,
                  itemBuilder: (context, i) => Container(
                    color: i.isOdd
                        ? theme.colorScheme.surfaceContainerLow
                        : null,
                    child: _row(body[i], theme.textTheme.bodySmall),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _row(List<dynamic> cells, TextStyle? style) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          for (var c = 0; c < cells.length; c++)
            Expanded(
              // Timestamps are long; give the first column more room.
              flex: c == 0 ? 3 : 1,
              child: Text(
                _formatCell(cells[c]),
                style: style,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
  }

  static String _formatCell(dynamic value) {
    final text = value.toString().trim();
    // Show ISO timestamps as time of day to save space.
    if (text.contains('T')) {
      final date = DateTime.tryParse(text);
      if (date != null) return DateFormat('HH:mm:ss.SSS').format(date);
    }
    // Cells come back as strings; shorten decimals like 43.18273 -> 43.18.
    if (text.contains('.')) {
      final number = double.tryParse(text);
      if (number != null) return number.toStringAsFixed(2);
    }
    return text;
  }
}
