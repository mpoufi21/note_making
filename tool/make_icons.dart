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

  // Notification icons: Android and browsers draw only the alpha channel, in
  // white, so the bunny becomes a filled silhouette with see-through eyes.
  final shape = _silhouette(ink);
  void writeBadge(String path, int size) {
    final canvas = img.Image(width: size, height: size, numChannels: 4);
    final h = (size * 20 / 24).round(); // Android keeps a 2 dp margin on a 24 dp icon
    final art = img.copyResize(shape, height: h, interpolation: img.Interpolation.average);
    img.compositeImage(canvas, art, center: true);
    File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync(img.encodePng(canvas));
    stdout.writeln('wrote $path');
  }

  const densities = {'mdpi': 24, 'hdpi': 36, 'xhdpi': 48, 'xxhdpi': 72, 'xxxhdpi': 96};
  for (final MapEntry(key: density, value: size) in densities.entries) {
    writeBadge('android/app/src/main/res/drawable-$density/ic_notification.png', size);
  }
  writeBadge('web/icons/badge-96.png', 96);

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

/// White, filled version of [ink]: everything inside the outline is solid,
/// and the separate marks inside it (eyes, nose) are cut out.
img.Image _silhouette(img.Image ink) {
  final w = ink.width, h = ink.height;
  final inked = List.generate(w * h, (i) => ink.getPixel(i % w, i ~/ w).a >= 128);

  // Paper reachable from the border is outside the bunny.
  final outside = List.filled(w * h, false);
  final queue = <int>[
    for (var x = 0; x < w; x++) ...[x, (h - 1) * w + x],
    for (var y = 0; y < h; y++) ...[y * w, y * w + w - 1],
  ];
  while (queue.isNotEmpty) {
    final i = queue.removeLast();
    if (outside[i] || inked[i]) continue;
    outside[i] = true;
    final x = i % w, y = i ~/ w;
    if (x > 0) queue.add(i - 1);
    if (x < w - 1) queue.add(i + 1);
    if (y > 0) queue.add(i - w);
    if (y < h - 1) queue.add(i + w);
  }

  // Ink components: the biggest is the outline, the rest are the face.
  final component = List.filled(w * h, -1);
  final sizes = <int>[];
  for (var start = 0; start < w * h; start++) {
    if (!inked[start] || component[start] >= 0) continue;
    final id = sizes.length;
    var size = 0;
    final stack = [start];
    component[start] = id;
    while (stack.isNotEmpty) {
      final i = stack.removeLast();
      size++;
      final x = i % w, y = i ~/ w;
      for (final j in [
        if (x > 0) i - 1,
        if (x < w - 1) i + 1,
        if (y > 0) i - w,
        if (y < h - 1) i + w,
      ]) {
        if (inked[j] && component[j] < 0) {
          component[j] = id;
          stack.add(j);
        }
      }
    }
    sizes.add(size);
  }
  final outline = sizes.indexOf(sizes.reduce(max));

  final out = img.Image(width: w, height: h, numChannels: 4);
  for (final p in out) {
    final i = p.y.toInt() * w + p.x.toInt();
    final face = inked[i] && component[i] != outline;
    p.setRgba(255, 255, 255, outside[i] || face ? 0 : 255);
  }
  return out;
}
