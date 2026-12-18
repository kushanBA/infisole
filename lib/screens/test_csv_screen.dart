import 'dart:developer';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

class TestCsvScreen extends StatefulWidget {
  const TestCsvScreen({super.key});

  @override
  State<TestCsvScreen> createState() => _TestCsvScreenState();
}

class _TestCsvScreenState extends State<TestCsvScreen> {
  final list = [
    ["Id", "Name", "Number"],
    ["kushan", "bandara", "55"],
    ["kushan", "bandara", "55"],
  ];
  Future<File> saveFile(String csv) async {
    final directory = await getApplicationDocumentsDirectory();
    final now = DateTime.now();
    final formattedDate = DateFormat(
      'yyyy-MM-dd HH.mm.ss',
    ).format(now).toString();
    final files = File('${directory.path}/$formattedDate|emplo.csv');
    return await files.writeAsString(csv);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: .center,
          children: [
            ElevatedButton(
              onPressed: () async {
                final directory = await getApplicationDocumentsDirectory();
                final files = directory.listSync().whereType<File>().where(
                  (file) => file.path.endsWith('emplo.csv'),
                );
                for (final i in files) {
                  final content = await i.readAsString();
                  final rows = csv.decode(content);
                  log(content);
                  log(rows.toString());
                  log(i.path);
                }
              },
              child: Text("Genarate"),
            ),
            ElevatedButton(
              onPressed: () async {
                final data = csv.encode(list);
                final path = await saveFile(data);
                log(path.path);
                log(data);
              },
              child: Text("Save"),
            ),
          ],
        ),
      ),
    );
  }
}
