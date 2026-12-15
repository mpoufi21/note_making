// Builds the app icon PNGs from the bunny in `logo/Class Notes.png`.
// Run: dart run tool/make_icons.dart   then: dart run flutter_launcher_icons
//
// The logo's lettering is left out: it is unreadable at launcher-icon size,
// and phones print the app name under the icon anyway.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

void main() {
  final logo = img.decodePng(File('logo/Class Notes.png').readAsBytesSync())!;
  final bg = logo.getPixel(4, 4);
  final ink = _bunnyInk(logo, bg.luminanceNormalized.toDouble());

  void write(String path, {required int size, required double height, required bool opaque}) {
    final canvas = img.Image(width: size, height: size, numChannels: 4);
    if (opaque) {
      img.fill(canvas, color: img.ColorRgba8(bg.r.toInt(), bg.g.toInt(), bg.b.toInt(), 255));
    }
    final h = (size * height).round();
    final art = img.copyResize(ink, height: h, interpolation: img.Interpolation.average);
    img.compositeImage(canvas, art, center: true);
    File(path).writeAsBytesSync(img.encodePng(canvas));
    stdout.writeln('wrote $path');
  }

  // Full-bleed icon (iOS, web, legacy Android), also the in-app logo.
  write('assets/icon/icon.png', size: 1024, height: 0.62, opaque: true);
  write('assets/icon/logo.png', size: 256, height: 0.62, opaque: true);
  // Android adaptive icons show only a centre circle about 61% wide.
  write('assets/icon/foreground.png', size: 1024, height: 0.48, opaque: false);

  final hex = [bg.r, bg.g, bg.b].map((c) => c.toInt().toRadixString(16).padLeft(2, '0')).join();
  stdout.writeln('logo background: #${hex.toUpperCase()} (pubspec adaptive_icon_background)');
}

/// The bunny's lines as black on transparent, cropped to the drawing, with the
/// strokes thickened about 2x: the original 15 px lines would be under a
/// pixel wide on a 48 px launcher icon.
///
/// The bunny is the first block of rows containing ink; the lettering below
/// it is separated by blank rows.
img.Image _bunnyInk(img.Image logo, double bgLum) {
  bool inked(int x, int y) => logo.getPixel(x, y).luminanceNormalized < bgLum * 0.5;
  bool rowInked(int y) => Iterable.generate(logo.width).any((x) => inked(x, y));

  var top = 0;
  while (!rowInked(top)) {
    top++;
  }
  var bottom = top;
  while (rowInked(bottom + 1)) {
    bottom++;
  }
  var left = logo.width, right = 0;
  for (var y = top; y <= bottom; y++) {
    for (var x = 0; x < logo.width; x++) {
      if (inked(x, y)) {
        left = min(left, x);
        right = max(right, x);
      }
    }
  }

  // Margin for the thickened, anti-aliased edges.
  const grow = 8, pad = grow + 4;
  final w = right - left + 1 + 2 * pad, h = bottom - top + 1 + 2 * pad;
  final alpha = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final lum = logo.getPixel(x + left - pad, y + top - pad).luminanceNormalized.toDouble();
      alpha[y * w + x] = (((bgLum - lum) / bgLum).clamp(0.0, 1.0) * 255).round();
    }
  }

  // Round dilation: each pixel takes the strongest ink within `grow` pixels.
  final disk = [
    for (var dy = -grow; dy <= grow; dy++)
      for (var dx = -grow; dx <= grow; dx++)
        if (dx * dx + dy * dy <= grow * grow) (dx, dy),
  ];
  final out = img.Image(width: w, height: h, numChannels: 4);
  for (final p in out) {
    var a = 0;
    for (final (dx, dy) in disk) {
      final x = p.x + dx, y = p.y + dy;
      if (x >= 0 && y >= 0 && x < w && y < h && alpha[y * w + x] > a) a = alpha[y * w + x];
    }
    p.setRgba(17, 17, 17, a);
  }
  return out;
}
