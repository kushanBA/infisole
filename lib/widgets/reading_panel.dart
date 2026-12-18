import 'package:flutter/material.dart';

import '../models/foot_reading.dart';

/// X, Y, Z values and a pressure bar for the latest reading.
class ReadingPanel extends StatelessWidget {
  const ReadingPanel({super.key, required this.reading});

  final FootReading? reading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pressure = reading?.normalizedZ ?? 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _value(theme, 'X', reading?.x),
              _value(theme, 'Y', reading?.y),
              _value(theme, 'Z (pressure)', reading?.z),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: pressure,
              minHeight: 10,
              color: Color.lerp(Colors.orange, Colors.red, pressure),
              backgroundColor: theme.colorScheme.surface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _value(ThemeData theme, String label, double? value) {
    return Column(
      children: [
        Text(label, style: theme.textTheme.labelMedium),
        Text(
          value == null ? '--' : value.toStringAsFixed(1),
          style: theme.textTheme.titleLarge
              ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ],
    );
  }
}
