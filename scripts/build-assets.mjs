import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';

// Resize the generated master artwork; never redraw or substitute the icon.
const source = fs.readFileSync('assets/app-icon-master.png');
const output = 'Bookshelf/Resources/Assets.xcassets/AppIcon.appiconset';
fs.mkdirSync(output, { recursive: true });
if (source.subarray(0, 8).toString('hex') !== '89504e470d0a1a0a') throw Error('Expected PNG master artwork');
const width = source.readUInt32BE(16), height = source.readUInt32BE(20);
const depth = source[24], type = source[25], channels = type === 2 ? 3 : type === 6 ? 4 : 0;
if (width !== height || width < 1024 || depth !== 8 || !channels || source[28] !== 0)
  throw Error('Master must be a square, non-interlaced RGB/RGBA 8-bit PNG of at least 1024 pixels');
const compressed = [];
for (let offset = 8; offset < source.length;) {
  const length = source.readUInt32BE(offset), name = source.toString('ascii', offset + 4, offset + 8);
  if (name === 'IDAT') compressed.push(source.subarray(offset + 8, offset + 8 + length));
  offset += length + 12;
}
const filtered = zlib.inflateSync(Buffer.concat(compressed)), stride = width * channels;
if (filtered.length !== (stride + 1) * height) throw Error('Unexpected PNG pixel layout');
const pixels = Buffer.alloc(stride * height);
function paeth(a, b, c) {
  const p = a + b - c, x = Math.abs(p - a), y = Math.abs(p - b), z = Math.abs(p - c);
  return x <= y && x <= z ? a : y <= z ? b : c;
}
for (let y = 0; y < height; y++) {
  const filter = filtered[y * (stride + 1)];
  if (filter > 4) throw Error('Unsupported PNG row filter');
  for (let x = 0; x < stride; x++) {
    const a = x >= channels ? pixels[y * stride + x - channels] : 0;
    const b = y ? pixels[(y - 1) * stride + x] : 0;
    const c = y && x >= channels ? pixels[(y - 1) * stride + x - channels] : 0;
    const predictor = [0, a, b, Math.floor((a + b) / 2), paeth(a, b, c)][filter];
    pixels[y * stride + x] = (filtered[y * (stride + 1) + 1 + x] + predictor) & 255;
  }
}
const crcTable = Array.from({ length: 256 }, (_, n) => {
  for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1;
  return n >>> 0;
});
function crc(bytes) {
  let value = 0xffffffff;
  for (const byte of bytes) value = crcTable[(value ^ byte) & 255] ^ (value >>> 8);
  return (value ^ 0xffffffff) >>> 0;
}
function chunk(name, data) {
  const tag = Buffer.from(name), length = Buffer.alloc(4), checksum = Buffer.alloc(4);
  length.writeUInt32BE(data.length);
  checksum.writeUInt32BE(crc(Buffer.concat([tag, data])));
  return Buffer.concat([length, tag, data, checksum]);
}
function icon(size) {
  const raw = Buffer.alloc((size * 3 + 1) * size), ratio = width / size, area = ratio * ratio;
  for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
    const left = x * ratio, right = (x + 1) * ratio, top = y * ratio, bottom = (y + 1) * ratio;
    const sum = [0, 0, 0];
    for (let sy = Math.floor(top); sy < Math.ceil(bottom) && sy < height; sy++)
      for (let sx = Math.floor(left); sx < Math.ceil(right) && sx < width; sx++) {
        const weight = (Math.min(right, sx + 1) - Math.max(left, sx)) * (Math.min(bottom, sy + 1) - Math.max(top, sy));
        const index = (sy * width + sx) * channels, alpha = channels === 4 ? pixels[index + 3] / 255 : 1;
        for (let c = 0; c < 3; c++) sum[c] += (pixels[index + c] * alpha + [250, 246, 239][c] * (1 - alpha)) * weight;
      }
    const offset = y * (size * 3 + 1) + 1 + x * 3;
    for (let c = 0; c < 3; c++) raw[offset + c] = Math.round(sum[c] / area);
  }
  const header = Buffer.alloc(13);
  header.writeUInt32BE(size, 0); header.writeUInt32BE(size, 4); header[8] = 8; header[9] = 2;
  return Buffer.concat([source.subarray(0, 8), chunk('IHDR', header), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]);
}
const images = [];
for (const [point, scale] of [[20, 2], [20, 3], [29, 2], [29, 3], [40, 2], [40, 3], [60, 2], [60, 3]]) {
  const filename = 'icon-' + point * scale + '.png';
  fs.writeFileSync(path.join(output, filename), icon(point * scale));
  images.push({ idiom: 'iphone', size: point + 'x' + point, scale: scale + 'x', filename });
}
fs.writeFileSync(path.join(output, 'icon-1024.png'), icon(1024));
images.push({ idiom: 'ios-marketing', size: '1024x1024', scale: '1x', filename: 'icon-1024.png' });
fs.writeFileSync(path.join(output, 'Contents.json'), JSON.stringify({ images, info: { author: 'xcode', version: 1 } }, null, 2) + '\n');
console.log('Generated all opaque RGB AppIcon sizes from the image-generated master.');
