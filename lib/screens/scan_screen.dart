import 'dart:async';

import 'package:flutter/material.dart';

import '../models/shoe_device.dart';
import '../services/shoe_service.dart';
import 'foot_screen.dart';

/// Screen 1: scan for shoes and connect to one.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key, required this.service});

  final ShoeService service;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  List<ShoeDevice> _devices = const [];
  bool _scanning = false;
  String? _connectingId;
  late final StreamSubscription<List<ShoeDevice>> _resultsSub;
  late final StreamSubscription<bool> _scanningSub;

  @override
  void initState() {
    super.initState();
    _resultsSub = widget.service.scanResults.listen(
      (devices) => setState(() => _devices = devices),
    );
    _scanningSub = widget.service.isScanning.listen(
      (scanning) => setState(() => _scanning = scanning),
    );
    _startScan();
  }

  Future<void> _startScan() async {
    try {
      await widget.service.startScan();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  void dispose() {
    _resultsSub.cancel();
    _scanningSub.cancel();
    widget.service.stopScan();
    super.dispose();
  }

  Future<void> _connect(ShoeDevice device) async {
    setState(() => _connectingId = device.id);
    try {
      await widget.service.connect(device);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => FootScreen(service: widget.service, device: device),
        ),
      );
      await widget.service.disconnect();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not connect to ${device.name}: $e')),
      );
    } finally {
      if (mounted) setState(() => _connectingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Connect Shoe'),
        actions: [
          if (_scanning)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _startScan,
        child: _devices.isEmpty
            ? ListView(
                children: [
                  const SizedBox(height: 120),
                  Icon(
                    Icons.bluetooth_searching,
                    size: 72,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _scanning ? 'Searching for shoes…' : 'No shoes found',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              )
            : ListView.separated(
                itemCount: _devices.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final device = _devices[i];
                  final connecting = _connectingId == device.id;
                  return ListTile(
                    leading: const Icon(Icons.bluetooth),
                    title: Text(device.name),
                    subtitle: Text('${device.id} • ${device.rssi} dBm'),
                    trailing: connecting
                        ? const SizedBox.square(
                            dimension: 24,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : FilledButton(
                            onPressed: _connectingId == null
                                ? () => _connect(device)
                                : null,
                            child: const Text('Connect'),
                          ),
                  );
                },
              ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _scanning ? widget.service.stopScan : _startScan,
        icon: Icon(_scanning ? Icons.stop : Icons.search, size: 20),
        label: Text(
          _scanning ? 'Stop' : 'Scan',
          style: TextStyle(fontSize: 15),
        ),
      ),
    );
  }
}
