import 'dart:ui';

/// Which foot is shown. The two images are mirror images of each other
/// (sole view, toes up), both 505 x 976.
enum FootSide {
  left(
    label: 'Left',
    asset: 'assets/left_foot.png',
    footBounds: Rect.fromLTRB(0.085, 0.029, 0.747, 0.958),
    innerEdgeOnLeft: false,
  ),
  right(
    label: 'Right',
    asset: 'assets/right_foot.png',
    footBounds: Rect.fromLTRB(0.253, 0.029, 0.915, 0.958),
    innerEdgeOnLeft: true,
  );

  const FootSide({
    required this.label,
    required this.asset,
    required this.footBounds,
    required this.innerEdgeOnLeft,
  });

  final String label;
  final String asset;

  /// Where the foot outline sits inside the image (fractions of image size).
  final Rect footBounds;

  /// True when the big-toe (inner) side is on the left of the image.
  /// X = 0 is always the inner edge, so it's mirrored for the other foot.
  final bool innerEdgeOnLeft;

  static const imageAspectRatio = 505 / 976;
}
