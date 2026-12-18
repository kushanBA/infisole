import 'dart:collection';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

/// The inside of the foot outline, detected from the foot image's pixels.
///
/// Used to keep the pressure dot on the foot: positions are mapped across the
/// foot's real width at each height, and anything that still lands outside
/// (e.g. between toes) snaps to the nearest point inside.
class FootShape {
  FootShape._({
    required this.gridWidth,
    required this.gridHeight,
    required Uint8List inside,
    required Int32List nearestInside,
    required Int32List rowMin,
    required Int32List rowMax,
    required this.clipMask,
  })  : _inside = inside,
        _nearestInside = nearestInside,
        _rowMin = rowMin,
        _rowMax = rowMax;

  /// Analysis grid size; each cell covers [cellSize] x [cellSize] pixels.
  static const cellSize = 2;

  /// How far (in cells) the dot centre is kept away from the outline.
  static const wallMargin = 3;

  final int gridWidth;
  final int gridHeight;
  final Uint8List _inside;
  final Int32List _nearestInside;
  final Int32List _rowMin;
  final Int32List _rowMax;

  /// White-on-transparent image of the foot area, used to clip the dots so
  /// large ones don't spill outside the outline. Same aspect as the foot image.
  final ui.Image? clipMask;

  static Future<FootShape> loadAsset(String asset) async {
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final image = (await codec.getNextFrame()).image;
    final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final shape = fromRgba(rgba!.buffer.asUint8List(), image.width, image.height);
    final mask = await shape._buildClipImage();
    image.dispose();
    return shape._withClipMask(mask);
  }

  /// Detects the foot area from raw RGBA pixels of an outline drawing
  /// (dark lines on a light or transparent background).
  static FootShape fromRgba(Uint8List rgba, int width, int height) {
    final gw = (width / cellSize).ceil();
    final gh = (height / cellSize).ceil();
    final n = gw * gh;

    // 1. Outline cells: any dark, opaque pixel in the cell.
    final wall = Uint8List(n);
    for (var py = 0; py < height; py++) {
      for (var px = 0; px < width; px++) {
        final i = (py * width + px) * 4;
        final lum = (rgba[i] + rgba[i + 1] + rgba[i + 2]) / 3;
        if (rgba[i + 3] > 128 && lum < 200) {
          wall[(py ~/ cellSize) * gw + px ~/ cellSize] = 1;
        }
      }
    }

    // 2. Thicken the outline so small gaps in it are closed and the dot keeps
    //    a margin from the line.
    final wallDist = _distanceFrom(wall, gw, gh, wallMargin);
    final thickWall = Uint8List(n);
    for (var i = 0; i < n; i++) {
      if (wallDist[i] <= wallMargin) thickWall[i] = 1;
    }

    // 3. Outside = everything reachable from the image border without
    //    crossing the outline. Inside = the rest.
    final outside = Uint8List(n);
    final queue = Queue<int>();
    void seed(int i) {
      if (thickWall[i] == 0 && outside[i] == 0) {
        outside[i] = 1;
        queue.add(i);
      }
    }

    for (var x = 0; x < gw; x++) {
      seed(x);
      seed((gh - 1) * gw + x);
    }
    for (var y = 0; y < gh; y++) {
      seed(y * gw);
      seed(y * gw + gw - 1);
    }
    while (queue.isNotEmpty) {
      final i = queue.removeFirst();
      final x = i % gw, y = i ~/ gw;
      if (x > 0) seed(i - 1);
      if (x < gw - 1) seed(i + 1);
      if (y > 0) seed(i - gw);
      if (y < gh - 1) seed(i + gw);
    }

    final inside = Uint8List(n);
    for (var i = 0; i < n; i++) {
      if (thickWall[i] == 0 && outside[i] == 0) inside[i] = 1;
    }

    // 4. Nearest inside cell for every cell (multi-source BFS).
    final nearest = Int32List(n)..fillRange(0, n, -1);
    for (var i = 0; i < n; i++) {
      if (inside[i] == 1) {
        nearest[i] = i;
        queue.add(i);
      }
    }
    while (queue.isNotEmpty) {
      final i = queue.removeFirst();
      final x = i % gw, y = i ~/ gw;
      void visit(int j) {
        if (nearest[j] == -1) {
          nearest[j] = nearest[i];
          queue.add(j);
        }
      }

      if (x > 0) visit(i - 1);
      if (x < gw - 1) visit(i + 1);
      if (y > 0) visit(i - gw);
      if (y < gh - 1) visit(i + gw);
    }

    // 5. Left/right extent of the inside on each row.
    final rowMin = Int32List(gh)..fillRange(0, gh, -1);
    final rowMax = Int32List(gh)..fillRange(0, gh, -1);
    for (var y = 0; y < gh; y++) {
      for (var x = 0; x < gw; x++) {
        if (inside[y * gw + x] == 1) {
          if (rowMin[y] == -1) rowMin[y] = x;
          rowMax[y] = x;
        }
      }
    }

    return FootShape._(
      gridWidth: gw,
      gridHeight: gh,
      inside: inside,
      nearestInside: nearest,
      rowMin: rowMin,
      rowMax: rowMax,
      clipMask: null,
    );
  }

  bool get isEmpty => !_inside.contains(1);

  bool isInside(Offset imageFraction) {
    final x = (imageFraction.dx * gridWidth).floor().clamp(0, gridWidth - 1);
    final y = (imageFraction.dy * gridHeight).floor().clamp(0, gridHeight - 1);
    return _inside[y * gridWidth + x] == 1;
  }

  /// Position on the foot for a reading, as fractions of the image size.
  ///
  /// [xFraction]: 0 = inner (left in the image) edge, 1 = outer edge, measured
  /// across the foot's real width at that height.
  /// [imageYFraction]: vertical position as a fraction of the image height.
  Offset place(double xFraction, double imageYFraction) {
    if (isEmpty) return Offset(xFraction, imageYFraction);

    final row = (imageYFraction * gridHeight).floor().clamp(0, gridHeight - 1);
    double cellX;
    if (_rowMin[row] != -1) {
      cellX = _rowMin[row] + xFraction * (_rowMax[row] - _rowMin[row]);
    } else {
      cellX = xFraction * (gridWidth - 1);
    }

    final col = cellX.round().clamp(0, gridWidth - 1);
    final cell = _nearestInside[row * gridWidth + col];
    final cx = cell % gridWidth, cy = cell ~/ gridWidth;
    if (cx == col && cy == row) {
      return Offset(
        (cellX + 0.5) / gridWidth,
        imageYFraction.clamp(0.0, 1.0),
      );
    }
    return Offset((cx + 0.5) / gridWidth, (cy + 0.5) / gridHeight);
  }

  /// BFS distance (in cells) from any set cell, capped at [maxDist] + 1.
  static Uint8List _distanceFrom(Uint8List source, int gw, int gh, int maxDist) {
    final n = gw * gh;
    final dist = Uint8List(n)..fillRange(0, n, maxDist + 1);
    final queue = Queue<int>();
    for (var i = 0; i < n; i++) {
      if (source[i] == 1) {
        dist[i] = 0;
        queue.add(i);
      }
    }
    while (queue.isNotEmpty) {
      final i = queue.removeFirst();
      final d = dist[i] + 1;
      if (d > maxDist) continue;
      final x = i % gw, y = i ~/ gw;
      void visit(int j) {
        if (dist[j] > d) {
          dist[j] = d;
          queue.add(j);
        }
      }

      if (x > 0) visit(i - 1);
      if (x < gw - 1) visit(i + 1);
      if (y > 0) visit(i - gw);
      if (y < gh - 1) visit(i + gw);
    }
    return dist;
  }

  /// Inside area grown back out to the outline, as RGBA pixels (one per cell).
  Uint8List clipMaskPixels() {
    final n = gridWidth * gridHeight;
    final dist = _distanceFrom(_inside, gridWidth, gridHeight, wallMargin + 1);
    final pixels = Uint8List(n * 4);
    for (var i = 0; i < n; i++) {
      if (dist[i] <= wallMargin + 1) {
        pixels.fillRange(i * 4, i * 4 + 4, 255);
      }
    }
    return pixels;
  }

  Future<ui.Image> _buildClipImage() async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(clipMaskPixels());
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: gridWidth,
      height: gridHeight,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    return (await codec.getNextFrame()).image;
  }

  FootShape _withClipMask(ui.Image mask) => FootShape._(
        gridWidth: gridWidth,
        gridHeight: gridHeight,
        inside: _inside,
        nearestInside: _nearestInside,
        rowMin: _rowMin,
        rowMax: _rowMax,
        clipMask: mask,
      );
}
