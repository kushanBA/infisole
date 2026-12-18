import 'package:flutter/material.dart';

import '../config/sensor_config.dart';
import '../models/foot_reading.dart';
import '../models/foot_shape.dart';
import '../models/foot_side.dart';
import '../models/y_calibration.dart';

/// A labelled horizontal line across the foot, used while calibrating.
class FootGuideLine {
  const FootGuideLine({required this.fraction, required this.label});

  /// Foot-height fraction: 0 = top of toes, 1 = heel.
  final double fraction;
  final String label;
}

/// Draws the foot image with a red pressure dot at the reading's (x, y),
/// sized by its z value. Older readings are drawn as a fading trail.
class PressureFootView extends StatefulWidget {
  const PressureFootView({
    super.key,
    required this.side,
    required this.readings,
    required this.calibration,
    this.guideLines = const [],
    this.onTapFoot,
  });

  final FootSide side;

  /// Most recent reading last.
  final List<FootReading> readings;
  final YCalibration calibration;
  final List<FootGuideLine> guideLines;

  /// Called with the tapped foot-height fraction (0 = toes, 1 = heel).
  final ValueChanged<double>? onTapFoot;

  /// Each foot's outline is detected once per app run and shared.
  static final _shapes = <FootSide, Future<FootShape>>{};

  static Future<FootShape> _shapeFor(FootSide side) =>
      _shapes.putIfAbsent(side, () => FootShape.loadAsset(side.asset));

  @override
  State<PressureFootView> createState() => _PressureFootViewState();
}

class _PressureFootViewState extends State<PressureFootView> {
  FootShape? _shape;

  @override
  void initState() {
    super.initState();
    _loadShape();
  }

  @override
  void didUpdateWidget(PressureFootView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.side != widget.side) {
      _shape = null;
      _loadShape();
    }
  }

  void _loadShape() {
    final side = widget.side;
    PressureFootView._shapeFor(side).then((shape) {
      if (mounted && widget.side == side) setState(() => _shape = shape);
    });
  }

  @override
  Widget build(BuildContext context) {
    final side = widget.side;
    final footBounds = side.footBounds;
    final onTapFoot = widget.onTapFoot;

    return AspectRatio(
      aspectRatio: FootSide.imageAspectRatio,
      child: LayoutBuilder(
        builder: (context, constraints) => GestureDetector(
          onTapUp: onTapFoot == null
              ? null
              : (details) {
                  final imageY =
                      details.localPosition.dy / constraints.maxHeight;
                  final footY = (imageY - footBounds.top) / footBounds.height;
                  onTapFoot(footY.clamp(0.0, 1.0));
                },
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(side.asset, fit: BoxFit.fill, gaplessPlayback: true),
              CustomPaint(
                painter: _PressurePainter(
                  innerEdgeOnLeft: side.innerEdgeOnLeft,
                  readings: widget.readings,
                  calibration: widget.calibration,
                  guideLines: widget.guideLines,
                  footBounds: footBounds,
                  shape: _shape,
                  labelStyle: Theme.of(context).textTheme.labelMedium!,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PressurePainter extends CustomPainter {
  _PressurePainter({
    required this.readings,
    required this.calibration,
    required this.guideLines,
    required this.footBounds,
    required this.shape,
    required this.labelStyle,
    required this.innerEdgeOnLeft,
  });

  /// See [FootSide.innerEdgeOnLeft].
  final bool innerEdgeOnLeft;
  final List<FootReading> readings;
  final YCalibration calibration;
  final List<FootGuideLine> guideLines;
  final Rect footBounds;

  /// Null until the foot outline has been detected; dots then fall back to
  /// the bounding box and aren't clipped.
  final FootShape? shape;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final foot = Rect.fromLTRB(
      footBounds.left * size.width,
      footBounds.top * size.height,
      footBounds.right * size.width,
      footBounds.bottom * size.height,
    );

    _paintGuideLines(canvas, size, foot);

    final mask = shape?.clipMask;
    if (mask == null) {
      _paintReadings(canvas, size, foot);
      return;
    }

    // Draw dots on a layer, then keep only the parts inside the foot.
    final bounds = Offset.zero & size;
    canvas.saveLayer(bounds, Paint());
    _paintReadings(canvas, size, foot);
    canvas.drawImageRect(
      mask,
      Rect.fromLTWH(0, 0, mask.width.toDouble(), mask.height.toDouble()),
      bounds,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..filterQuality = FilterQuality.low,
    );
    canvas.restore();
  }

  Offset _dotCenter(FootReading r, Size size, Rect foot) {
    final footY = calibration.yToFraction(r.y);
    // Fraction from the left of the image; X = 0 is the inner (big-toe) edge.
    final xFromLeft = innerEdgeOnLeft ? r.normalizedX : 1 - r.normalizedX;
    final shape = this.shape;
    if (shape == null) {
      return Offset(
        foot.left + xFromLeft * foot.width,
        foot.top + footY * foot.height,
      );
    }
    final imageY = footBounds.top + footY * footBounds.height;
    final p = shape.place(xFromLeft, imageY);
    return Offset(p.dx * size.width, p.dy * size.height);
  }

  void _paintGuideLines(Canvas canvas, Size size, Rect foot) {
    final linePaint = Paint()
      ..color = Colors.blue
      ..strokeWidth = 2;

    for (final line in guideLines) {
      final y = foot.top + line.fraction * foot.height;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);

      final text = TextPainter(
        text: TextSpan(
          text: line.label,
          style: labelStyle.copyWith(color: Colors.blue, fontWeight: FontWeight.bold),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(4, y - text.height - 2));
    }
  }

  void _paintReadings(Canvas canvas, Size size, Rect foot) {
    if (readings.isEmpty) return;

    final minR = foot.width * SensorConfig.minDotRadiusFraction;
    final maxR = foot.width * SensorConfig.maxDotRadiusFraction;

    for (var i = 0; i < readings.length; i++) {
      final r = readings[i];
      if (r.normalizedZ <= 0) continue;

      final isCurrent = i == readings.length - 1;
      // Trail fades from ~0 (oldest) up to 0.35 (just before current).
      final opacity = isCurrent ? 1.0 : 0.35 * (i + 1) / readings.length;

      final center = _dotCenter(r, size, foot);
      final radius = minR + (maxR - minR) * r.normalizedZ;

      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            Color.lerp(Colors.orange, Colors.red, r.normalizedZ)!
                .withValues(alpha: opacity),
            Colors.red.withValues(alpha: opacity * 0.6),
            Colors.red.withValues(alpha: 0),
          ],
          stops: const [0.0, 0.6, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: radius));

      canvas.drawCircle(center, radius, paint);

      if (isCurrent) {
        canvas.drawCircle(
          center,
          minR * 0.6,
          Paint()..color = Colors.red.shade900,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_PressurePainter oldDelegate) =>
      oldDelegate.readings != readings ||
      oldDelegate.calibration != calibration ||
      oldDelegate.guideLines != guideLines ||
      oldDelegate.shape != shape ||
      oldDelegate.innerEdgeOnLeft != innerEdgeOnLeft;
}
