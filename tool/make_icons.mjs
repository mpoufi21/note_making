// Renders the app icon PNGs used by flutter_launcher_icons.
// Run: node tool/make_icons.mjs   then: dart run flutter_launcher_icons
import { deflateSync } from 'node:zlib';
import { mkdirSync, writeFileSync } from 'node:fs';

const N = 1024;
const brandA = [0x5b, 0x5b, 0xd6];
const brandB = [0x8e, 0x4e, 0xc6];
const amber = [0xff, 0xb2, 0x24];

const clamp = (v, lo = 0, hi = 1) => Math.min(hi, Math.max(lo, v));

// Signed distance from (px, py) to a rounded rectangle centred at (cx, cy).
function roundRect(px, py, cx, cy, hw, hh, r) {
  const qx = Math.abs(px - cx) - (hw - r);
  const qy = Math.abs(py - cy) - (hh - r);
  const outside = Math.hypot(Math.max(qx, 0), Math.max(qy, 0));
  return outside + Math.min(Math.max(qx, qy), 0) - r;
}

// Shapes in 1024-unit space; `scale` shrinks them toward the centre.
function shapes(scale) {
  const s = (v) => 512 + (v - 512) * scale;
  const k = (v) => v * scale;
  const lines = [380, 460, 540].map((y) => ({ y, hw: 170, x: 512 }));
  lines.push({ y: 620, hw: 100, x: 442 });
  return [
    // soft shadow
    { sdf: (x, y) => roundRect(x, y, s(512), s(530), k(250), k(300), k(52)), color: [0, 0, 0], alpha: 0.22, soft: k(28) },
    // page
    { sdf: (x, y) => roundRect(x, y, s(512), s(512), k(250), k(300), k(52)), color: [255, 255, 255], alpha: 1 },
    // text lines
    ...lines.map((l) => ({
      sdf: (x, y) => roundRect(x, y, s(l.x), s(l.y), k(l.hw), k(16), k(16)),
      color: brandA,
      alpha: 0.9,
    })),
    // bookmark ribbon
    { sdf: (x, y) => roundRect(x, y, s(640), s(250), k(34), k(80), k(12)), color: amber, alpha: 1 },
  ];
}

function render({ background, scale }) {
  const px = Buffer.alloc(N * N * 4);
  const list = shapes(scale);
  for (let y = 0; y < N; y++) {
    for (let x = 0; x < N; x++) {
      let r = 0, g = 0, b = 0, a = 0;
      if (background) {
        const t = clamp((x + y) / (2 * N));
        r = brandA[0] + (brandB[0] - brandA[0]) * t;
        g = brandA[1] + (brandB[1] - brandA[1]) * t;
        b = brandA[2] + (brandB[2] - brandA[2]) * t;
        a = 1;
      }
      for (const sh of list) {
        const d = sh.sdf(x + 0.5, y + 0.5);
        const cover = sh.soft ? clamp(0.5 - d / sh.soft) : clamp(0.5 - d);
        const sa = cover * sh.alpha;
        if (sa <= 0) continue;
        const outA = sa + a * (1 - sa);
        r = (sh.color[0] * sa + r * a * (1 - sa)) / outA;
        g = (sh.color[1] * sa + g * a * (1 - sa)) / outA;
        b = (sh.color[2] * sa + b * a * (1 - sa)) / outA;
        a = outA;
      }
      const i = (y * N + x) * 4;
      px[i] = Math.round(r);
      px[i + 1] = Math.round(g);
      px[i + 2] = Math.round(b);
      px[i + 3] = Math.round(a * 255);
    }
  }
  return encodePng(px);
}

const crcTable = Array.from({ length: 256 }, (_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});
function crc32(buf) {
  let c = 0xffffffff;
  for (const byte of buf) c = crcTable[(c ^ byte) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}
function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length);
  const body = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body));
  return Buffer.concat([len, body, crc]);
}
function encodePng(rgba) {
  const header = Buffer.alloc(13);
  header.writeUInt32BE(N, 0);
  header.writeUInt32BE(N, 4);
  header[8] = 8; // bit depth
  header[9] = 6; // RGBA
  const raw = Buffer.alloc(N * (N * 4 + 1));
  for (let y = 0; y < N; y++) {
    raw[y * (N * 4 + 1)] = 0; // filter: none
    rgba.copy(raw, y * (N * 4 + 1) + 1, y * N * 4, (y + 1) * N * 4);
  }
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', header),
    chunk('IDAT', deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

mkdirSync('assets/icon', { recursive: true });
writeFileSync('assets/icon/icon.png', render({ background: true, scale: 1 }));
// Android adaptive icons crop to the centre ~66%, so the foreground art is smaller.
writeFileSync('assets/icon/foreground.png', render({ background: false, scale: 0.72 }));
console.log('wrote assets/icon/icon.png and assets/icon/foreground.png');
