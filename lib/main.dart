import 'package:flutter/material.dart';
import 'package:infisole/screens/csv_files_screen.dart';

import 'screens/dev_test_screen.dart';
import 'screens/scan_screen.dart';
import 'services/ble_shoe_service.dart';
import 'services/mock_shoe_service.dart';
import 'services/shoe_service.dart';

/// Run with `flutter run --dart-define=MOCK=true` to use fake data instead of BLE.
const _useMock = bool.fromEnvironment('MOCK');

/// Run with `flutter run --dart-define=TEST=true` to open the CSV test page.
const _testPage = bool.fromEnvironment('TEST');

void main() {
  runApp(ShoeApp(service: _useMock ? MockShoeService() : BleShoeService()));
}

class ShoeApp extends StatelessWidget {
  const ShoeApp({super.key, required this.service});

  final ShoeService service;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Infisole',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.red),
      ),
      home: _testPage ? const CsvFilesScreen() : ScanScreen(service: service),
    );
  }
}
