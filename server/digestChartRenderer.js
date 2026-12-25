import zlib from "node:zlib";

// Zero-dependency 2x Retina Dark-Obsidian Cinema-KV PNG chart renderer for email clients
// (Gmail iOS/Web, Apple Mail, Outlook) where inline <svg> is stripped.

const CRC_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n += 1) {
    let c = n;
    for (let k = 0; k < 8; k += 1) {
      c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    }
    table[n] = c >>> 0;
  }
  return table;
})();

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i += 1) {
    c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type, data) {
  const typeBuf = Buffer.from(type, "ascii");
  const lenBuf = Buffer.alloc(4);
  lenBuf.writeUInt32BE(data.length, 0);
  const body = Buffer.concat([typeBuf, data]);
  const crcBuf = Buffer.alloc(4);
  crcBuf.writeUInt32BE(crc32(body), 0);
  return Buffer.concat([lenBuf, body, crcBuf]);
}

function encodeRgbaPng(width, height, rgba) {
  const stride = width * 4;
  const raw = Buffer.alloc((stride + 1) * height);
  for (let y = 0; y < height; y += 1) {
    const rowStart = y * (stride + 1);
    raw[rowStart] = 0; // filter type None
    rgba.copy(raw, rowStart + 1, y * stride, (y + 1) * stride);
  }
  const compressed = zlib.deflateSync(raw, { level: 6 });
  const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // RGBA
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;
  return Buffer.concat([
    sig,
    pngChunk("IHDR", ihdr),
    pngChunk("IDAT", compressed),
    pngChunk("IEND", Buffer.alloc(0))
  ]);
}

// Clean 5x7 tabular pixel font (ASCII digits, currency, uppercase/lowercase, signs)
const FONT_5X7 = {
  "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
  "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
  "2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
  "3": ["01110", "10001", "00001", "00110", "00001", "10001", "01110"],
  "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
  "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
  "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
  "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
  "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
  "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
  "$": ["00100", "01111", "10100", "01110", "00101", "11110", "00100"],
  "%": ["11001", "11010", "00010", "00100", "01000", "01011", "10011"],
  "+": ["00000", "00100", "00100", "11111", "00100", "00100", "00000"],
  "-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
  ".": ["00000", "00000", "00000", "00000", "00000", "01100", "01100"],
  "/": ["00001", "00010", "00010", "00100", "01000", "01000", "10000"],
  ":": ["00000", "01100", "01100", "00000", "01100", "01100", "00000"],
  "(": ["00010", "00100", "01000", "01000", "01000", "00100", "00010"],
  ")": ["01000", "00100", "00010", "00010", "00010", "00100", "01000"],
  " ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
  "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
  "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
  "C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
  "D": ["11100", "10010", "10001", "10001", "10001", "10010", "11100"],
  "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
  "F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
  "G": ["01110", "10001", "10000", "10111", "10001", "10001", "01110"],
  "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
  "I": ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
  "J": ["00111", "00010", "00010", "00010", "10010", "10010", "01100"],
  "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
  "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
  "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
  "N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
  "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
  "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
  "Q": ["01110", "10001", "10001", "10001", "10101", "10010", "01101"],
  "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
  "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
  "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
  "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
  "V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
  "W": ["10001", "10001", "10001", "10101", "10101", "11011", "10001"],
  "X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
  "Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
  "Z": ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
  "k": ["10000", "10000", "10010", "10100", "11000", "10100", "10010"],
  "m": ["00000", "00000", "11010", "10101", "10101", "10001", "10001"],
  "y": ["00000", "00000", "10001", "10001", "01111", "00001", "01110"],
  "r": ["00000", "00000", "10110", "11001", "10000", "10000", "10000"]
};

class RasterCanvas {
  constructor(width, height, bgTop = [8, 13, 21], bgBot = [12, 19, 30]) {
    this.w = width;
    this.h = height;
    this.buf = Buffer.alloc(width * height * 4);
    for (let y = 0; y < height; y += 1) {
      const t = height > 1 ? y / (height - 1) : 0;
      const r = Math.round(bgTop[0] + (bgBot[0] - bgTop[0]) * t);
      const g = Math.round(bgTop[1] + (bgBot[1] - bgTop[1]) * t);
      const b = Math.round(bgTop[2] + (bgBot[2] - bgTop[2]) * t);
      for (let x = 0; x < width; x += 1) {
        const i = (y * width + x) * 4;
        this.buf[i] = r;
        this.buf[i + 1] = g;
        this.buf[i + 2] = b;
        this.buf[i + 3] = 255;
      }
    }
  }

  blend(x, y, rgb, alpha) {
    const ix = Math.round(x);
    const iy = Math.round(y);
    if (ix < 0 || ix >= this.w || iy < 0 || iy >= this.h || alpha <= 0) return;
    const a = alpha > 1 ? 1 : alpha;
    const i = (iy * this.w + ix) * 4;
    const inv = 1 - a;
    this.buf[i] = Math.round(rgb[0] * a + this.buf[i] * inv);
    this.buf[i + 1] = Math.round(rgb[1] * a + this.buf[i + 1] * inv);
    this.buf[i + 2] = Math.round(rgb[2] * a + this.buf[i + 2] * inv);
    this.buf[i + 3] = 255;
  }

  fillRect(x, y, w, h, rgb, alpha = 1) {
    const x0 = Math.max(0, Math.floor(x));
    const y0 = Math.max(0, Math.floor(y));
    const x1 = Math.min(this.w - 1, Math.floor(x + w));
    const y1 = Math.min(this.h - 1, Math.floor(y + h));
    for (let py = y0; py <= y1; py += 1) {
      for (let px = x0; px <= x1; px += 1) {
        this.blend(px, py, rgb, alpha);
      }
    }
  }

  fillRoundedRect(x, y, w, h, r, rgb, alpha = 1) {
    const rad = Math.max(0, Math.min(r, w / 2, h / 2));
    const x0 = Math.max(0, Math.floor(x));
    const y0 = Math.max(0, Math.floor(y));
    const x1 = Math.min(this.w - 1, Math.ceil(x + w));
    const y1 = Math.min(this.h - 1, Math.ceil(y + h));
    for (let py = y0; py <= y1; py += 1) {
      for (let px = x0; px <= x1; px += 1) {
        const cx = Math.max(x + rad, Math.min(x + w - rad, px));
        const cy = Math.max(y + rad, Math.min(y + h - rad, py));
        const dx = px - cx;
        const dy = py - cy;
        const dist = Math.hypot(dx, dy);
        if (dist <= rad + 0.5) {
          const aa = dist <= rad - 0.5 ? 1 : Math.max(0, rad + 0.5 - dist);
          this.blend(px, py, rgb, alpha * aa);
        }
      }
    }
  }

  strokeRoundedRect(x, y, w, h, r, rgb, alpha = 1, thickness = 1.5) {
    const rad = Math.max(0, Math.min(r, w / 2, h / 2));
    const half = thickness / 2;
    const x0 = Math.max(0, Math.floor(x - thickness));
    const y0 = Math.max(0, Math.floor(y - thickness));
    const x1 = Math.min(this.w - 1, Math.ceil(x + w + thickness));
    const y1 = Math.min(this.h - 1, Math.ceil(y + h + thickness));
    for (let py = y0; py <= y1; py += 1) {
      for (let px = x0; px <= x1; px += 1) {
        const cx = Math.max(x + rad, Math.min(x + w - rad, px));
        const cy = Math.max(y + rad, Math.min(y + h - rad, py));
        const dist = Math.abs(Math.hypot(px - cx, py - cy) - rad);
        if (dist <= half + 0.6) {
          const aa = dist <= half ? 1 : Math.max(0, half + 0.6 - dist) / 0.6;
          this.blend(px, py, rgb, alpha * aa);
        }
      }
    }
  }

  fillCircle(cx, cy, radius, rgb, alpha = 1) {
    const x0 = Math.max(0, Math.floor(cx - radius - 1));
    const y0 = Math.max(0, Math.floor(cy - radius - 1));
    const x1 = Math.min(this.w - 1, Math.ceil(cx + radius + 1));
    const y1 = Math.min(this.h - 1, Math.ceil(cy + radius + 1));
    for (let py = y0; py <= y1; py += 1) {
      for (let px = x0; px <= x1; px += 1) {
        const d = Math.hypot(px - cx, py - cy);
        if (d <= radius + 0.6) {
          const aa = d <= radius - 0.5 ? 1 : Math.max(0, radius + 0.6 - d) / 1.1;
          this.blend(px, py, rgb, alpha * aa);
        }
      }
    }
  }

  drawSegment(x0, y0, x1, y1, rgb, width = 2, alpha = 1) {
    const dx = x1 - x0;
    const dy = y1 - y0;
    const len = Math.hypot(dx, dy);
    if (len < 0.001) {
      this.fillCircle(x0, y0, width / 2, rgb, alpha);
      return;
    }
    const half = width / 2;
    const minX = Math.max(0, Math.floor(Math.min(x0, x1) - half - 1.5));
    const maxX = Math.min(this.w - 1, Math.ceil(Math.max(x0, x1) + half + 1.5));
    const minY = Math.max(0, Math.floor(Math.min(y0, y1) - half - 1.5));
    const maxY = Math.min(this.h - 1, Math.ceil(Math.max(y0, y1) + half + 1.5));
    const lenSq = dx * dx + dy * dy;
    for (let py = minY; py <= maxY; py += 1) {
      for (let px = minX; px <= maxX; px += 1) {
        const t = Math.max(0, Math.min(1, ((px - x0) * dx + (py - y0) * dy) / lenSq));
        const projX = x0 + t * dx;
        const projY = y0 + t * dy;
        const dist = Math.hypot(px - projX, py - projY);
        if (dist <= half + 0.8) {
          const aa = dist <= half - 0.35 ? 1 : Math.max(0, half + 0.8 - dist) / 1.15;
          this.blend(px, py, rgb, alpha * aa);
        }
      }
    }
  }

  drawPolyline(pts, rgb, width = 2.4, alpha = 1) {
    for (let i = 0; i < pts.length - 1; i += 1) {
      this.drawSegment(pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1], rgb, width, alpha);
    }
  }

  drawDashedPolyline(pts, rgb, width = 2.0, alpha = 0.9, dashLen = 10, gapLen = 7) {
    let acc = 0;
    for (let i = 0; i < pts.length - 1; i += 1) {
      const [x0, y0] = pts[i];
      const [x1, y1] = pts[i + 1];
      const segLen = Math.hypot(x1 - x0, y1 - y0);
      if (segLen < 0.01) continue;
      let pos = 0;
      while (pos < segLen) {
        const cycle = (acc + pos) % (dashLen + gapLen);
        const drawing = cycle < dashLen;
        const step = Math.min(segLen - pos, drawing ? dashLen - cycle : dashLen + gapLen - cycle);
        if (drawing && step > 0.2) {
          const t0 = pos / segLen;
          const t1 = (pos + step) / segLen;
          this.drawSegment(x0 + (x1 - x0) * t0, y0 + (y1 - y0) * t0, x0 + (x1 - x0) * t1, y0 + (y1 - y0) * t1, rgb, width, alpha);
        }
        pos += step;
      }
      acc += segLen;
    }
  }

  fillAreaUnderPolyline(pts, baseY, rgb, topAlpha = 0.22, botAlpha = 0.01) {
    if (pts.length < 2) return;
    for (let i = 0; i < pts.length - 1; i += 1) {
      const [x0, y0] = pts[i];
      const [x1, y1] = pts[i + 1];
      const ix0 = Math.max(0, Math.floor(Math.min(x0, x1)));
      const ix1Raw = Math.min(this.w - 1, Math.floor(Math.max(x0, x1)));
      const ix1 = i < pts.length - 2 ? Math.max(ix0, ix1Raw - 1) : ix1Raw;
      const spanX = Math.max(0.001, x1 - x0);
      for (let px = ix0; px <= ix1; px += 1) {
        const t = Math.max(0, Math.min(1, (px - x0) / spanX));
        const topY = y0 + (y1 - y0) * t;
        const yStart = Math.max(0, Math.floor(Math.min(topY, baseY)));
        const yEnd = Math.min(this.h - 1, Math.floor(Math.max(topY, baseY)));
        const spanY = Math.max(1, yEnd - yStart);
        for (let py = yStart; py <= yEnd; py += 1) {
          const v = (py - yStart) / spanY;
          const a = topAlpha + (botAlpha - topAlpha) * v;
          this.blend(px, py, rgb, a);
        }
      }
    }
  }

  drawGlowDot(cx, cy, rgb, r = 5.5) {
    this.fillCircle(cx, cy, r * 2.6, rgb, 0.16);
    this.fillCircle(cx, cy, r * 1.6, rgb, 0.32);
    this.fillCircle(cx, cy, r, rgb, 1.0);
    this.fillCircle(cx, cy, Math.max(1.8, r * 0.44), [245, 250, 255], 0.95);
  }

  measureText(str, scale = 2) {
    const s = String(str || "");
    if (!s.length) return 0;
    return s.length * (6 * scale) - scale;
  }

  drawText(str, x, y, rgb, scale = 2, alpha = 1, align = "left") {
    const s = String(str || "");
    const totalW = this.measureText(s, scale);
    let cursorX = align === "right" ? x - totalW : align === "center" ? x - totalW / 2 : x;
    const baseY = Math.round(y);
    for (let c = 0; c < s.length; c += 1) {
      const ch = s[c];
      const glyph = FONT_5X7[ch] || FONT_5X7[ch.toUpperCase()] || FONT_5X7[" "];
      for (let row = 0; row < 7; row += 1) {
        const line = glyph[row];
        for (let col = 0; col < 5; col += 1) {
          if (line[col] === "1") {
            this.fillRect(cursorX + col * scale, baseY + row * scale, scale, scale, rgb, alpha);
          }
        }
      }
      cursorX += 6 * scale;
    }
  }

  drawPill(str, x, y, textRgb, borderRgb = textRgb, scale = 2, align = "left") {
    const tw = this.measureText(str, scale);
    const padX = 10;
    const padY = 6;
    const pw = tw + padX * 2;
    const ph = 7 * scale + padY * 2;
    const px = align === "right" ? x - pw : align === "center" ? x - pw / 2 : x;
    const py = y;
    this.fillRoundedRect(px, py, pw, ph, ph / 2, [10, 17, 27], 0.92);
    this.fillRoundedRect(px, py, pw, ph, ph / 2, borderRgb, 0.14);
    this.strokeRoundedRect(px, py, pw, ph, ph / 2, borderRgb, 0.65, 1.5);
    this.drawText(str, px + padX, py + padY, textRgb, scale, 1.0, "left");
    return { x: px, y: py, w: pw, h: ph };
  }

  toPngBuffer() {
    return encodeRgbaPng(this.w, this.h, this.buf);
  }
}

function fmtCompactUsd(val) {
  const n = Number(val);
  if (!Number.isFinite(n)) return "$0";
  const sign = n < 0 ? "-" : "";
  const abs = Math.abs(n);
  if (abs >= 999_500) return `${sign}$${(abs / 1e6).toFixed(2)}M`;
  if (abs >= 1e4) return `${sign}$${Math.round(abs / 1e3)}k`;
  if (abs >= 1e3) return `${sign}$${(abs / 1e3).toFixed(1)}k`;
  return `${sign}$${Math.round(abs)}`;
}

const C_MINT = [92, 224, 181];
const C_SKY = [125, 184, 240];
const C_AMBER = [242, 188, 96];
const C_CORAL = [236, 140, 152];
const C_SLATE = [82, 97, 110];
const C_MUTED = [148, 165, 184];
const C_GRID = [255, 255, 255];

/**
 * Chart 1: 2x Retina Dark-Obsidian YTD Family NAV Curve + Cumulative Net Deposits + Annual Target Line + Deposit Bars.
 */
export function renderYtdNavChartPng({
  navSeries = [],
  thisYearNavTargetUsd = 0,
  currentNavUsd = 0,
  ytdStartNavUsd = 0,
  asOf = ""
} = {}) {
  const W = 1280;
  const H = 460;
  const cv = new RasterCanvas(W, H, [7, 11, 18], [11, 17, 27]);
  cv.strokeRoundedRect(2, 2, W - 4, H - 4, 18, [255, 255, 255], 0.08, 1.5);

  const curYr = String(asOf || new Date().toISOString().slice(0, 10)).slice(0, 4);
  const allPts = Array.isArray(navSeries)
    ? navSeries
        .filter((p) => p && Number.isFinite(Number(p.nav)) && Number(p.nav) > 0)
        .map((p) => ({
          date: String(p.date || "").slice(0, 10),
          nav: Number(p.nav),
          cumDeposit: Number(p.cumDeposit || p.nav),
          depositBar: Number(p.depositBar || 0)
        }))
    : [];

  // Prefer strictly YTD points (+ prior year-end anchor with zeroed YTD bar if available)
  let pts = allPts.filter((p) => p.date.startsWith(`${curYr}-`));
  const priorAnchor = allPts.filter((p) => p.date < `${curYr}-01-01`).at(-1);
  if (priorAnchor && pts.length >= 1) {
    pts = [{ ...priorAnchor, depositBar: 0 }, ...pts];
  } else if (pts.length < 3 && allPts.length >= 2) {
    pts = allPts.slice(-24);
  }
  if (pts.length < 2) {
    const sNav = ytdStartNavUsd > 0 ? ytdStartNavUsd : Math.max(1000, currentNavUsd * 0.85);
    const eNav = currentNavUsd > 0 ? currentNavUsd : sNav;
    pts = [
      { date: `${curYr}-01-01`, nav: sNav, cumDeposit: sNav, depositBar: 0 },
      { date: String(asOf || `${curYr}-12-25`), nav: eNav, cumDeposit: sNav, depositBar: Math.max(0, eNav - sNav) * 0.4 }
    ];
  }

  const padL = 132;
  const padR = 46;
  const padT = 32;
  const curveH = 264;
  const barTop = padT + curveH + 36;
  const barH = 82;
  const plotW = W - padL - padR;

  const vals = [];
  for (const p of pts) {
    vals.push(p.nav, p.cumDeposit);
  }
  const dataMax = Math.max(...vals);
  const dataMin = Math.min(...vals);
  const showTarget = thisYearNavTargetUsd > 0 && thisYearNavTargetUsd <= dataMax * 2.1;
  if (showTarget) vals.push(thisYearNavTargetUsd);

  const rawMin = Math.min(...vals);
  const rawMax = Math.max(...vals);
  const spanRaw = Math.max(rawMax * 0.1, rawMax - rawMin);
  const yMin = Math.max(0, rawMin - spanRaw * 0.10);
  const yMax = rawMax + spanRaw * 0.14;
  const span = Math.max(1, yMax - yMin);

  const xOf = (i) => padL + (i / Math.max(1, pts.length - 1)) * plotW;
  const yOf = (v) => padT + curveH - ((v - yMin) / span) * curveH;

  // Horizontal grid + Y-axis labels
  for (let t = 0; t <= 4; t += 1) {
    const v = yMin + (span * t) / 4;
    const y = yOf(v);
    cv.drawSegment(padL, y, padL + plotW, y, C_GRID, 1, 0.07);
    cv.drawText(fmtCompactUsd(v), padL - 14, y - 7, C_MUTED, 2, 0.9, "right");
  }

  // Build curves
  const navCoords = pts.map((p, i) => [xOf(i), yOf(p.nav)]);
  const depCoords = [];
  for (let i = 0; i < pts.length; i += 1) {
    if (i > 0) depCoords.push([xOf(i), yOf(pts[i - 1].cumDeposit)]);
    depCoords.push([xOf(i), yOf(pts[i].cumDeposit)]);
  }

  // Vertical gradient area under NAV
  cv.fillAreaUnderPolyline(navCoords, padT + curveH, C_MINT, 0.20, 0.01);

  // Target line (Gold dashed + pill)
  if (showTarget) {
    const ty = Math.max(padT + 14, Math.min(padT + curveH - 12, yOf(thisYearNavTargetUsd)));
    cv.drawDashedPolyline([[padL, ty], [padL + plotW, ty]], C_AMBER, 2.2, 0.88, 12, 8);
    cv.drawPill(`TARGET ${fmtCompactUsd(thisYearNavTargetUsd)}`, padL + 12, Math.max(padT + 2, ty - 34), C_AMBER, C_AMBER, 2, "left");
  }

  // Cumulative net deposit stepped dashed line
  cv.drawDashedPolyline(depCoords, C_SKY, 2.6, 0.88, 10, 6);

  // Luminous Mint NAV curve (soft outer glow + crisp core)
  cv.drawPolyline(navCoords, C_MINT, 8.5, 0.16);
  cv.drawPolyline(navCoords, C_MINT, 4.0, 0.98);
  const lastPt = navCoords[navCoords.length - 1];
  cv.drawGlowDot(lastPt[0], lastPt[1], C_MINT, 6.0);

  // Terminal NAV pill (placed neatly left of last dot so never clipped)
  const lastNav = pts[pts.length - 1].nav;
  cv.drawPill(
    `NAV ${fmtCompactUsd(lastNav)}`,
    Math.min(padL + plotW - 6, lastPt[0] - 12),
    Math.max(padT + 2, Math.min(padT + curveH - 32, lastPt[1] - 34)),
    C_MINT,
    C_MINT,
    2,
    "right"
  );

  // Bottom Deposit Bars panel
  cv.drawSegment(padL, barTop - 8, padL + plotW, barTop - 8, C_GRID, 1, 0.08);
  cv.drawSegment(padL, barTop + barH, padL + plotW, barTop + barH, C_GRID, 1.4, 0.16);
  cv.drawText("FLOW", padL - 22, barTop + barH / 2 - 7, C_MUTED, 2, 0.78, "right");

  const maxBar = Math.max(1, ...pts.map((p) => Math.abs(p.depositBar)));
  const barW = Math.max(8, Math.min(28, (plotW / Math.max(1, pts.length)) * 0.56));
  let lastFlowLabelX = -999;
  for (let i = 0; i < pts.length; i += 1) {
    const b = pts[i].depositBar;
    if (Math.abs(b) < 10) continue;
    const cx = xOf(i);
    const bh = Math.max(6, (Math.abs(b) / maxBar) * (barH - 22));
    const bx = cx - barW / 2;
    const by = barTop + barH - bh;
    const col = b >= 0 ? C_MINT : C_CORAL;
    cv.fillRoundedRect(bx, by, barW, bh, 4, col, 0.84);
    if (Math.abs(b) >= maxBar * 0.45 && cx - lastFlowLabelX >= 92 && cx > padL + 34 && cx < padL + plotW - 34) {
      cv.drawText(
        `${b >= 0 ? "+" : ""}${fmtCompactUsd(b)}`,
        cx,
        Math.max(barTop - 4, by - 18),
        col,
        2,
        0.95,
        "center"
      );
      lastFlowLabelX = cx;
    }
  }

  // X-axis date ticks (start, 1/3, 2/3, end)
  const tickIdxs = [...new Set([0, Math.floor(pts.length / 3), Math.floor((pts.length * 2) / 3), pts.length - 1])];
  for (const idx of tickIdxs) {
    const lbl = pts[idx].date.slice(0, 7);
    const align = idx === 0 ? "left" : idx === pts.length - 1 ? "right" : "center";
    cv.drawText(lbl, xOf(idx), barTop + barH + 12, C_MUTED, 2, 0.85, align);
  }

  return cv.toPngBuffer();
}

/**
 * Chart 2: 2x Retina Dark-Obsidian Retirement Glidepath (Projected NAV vs Backward-PV Required Line)
 * + Bottom Yearly Planned Deposit Schedule Bars (showing Coast-FIRE cutoff & Phase 2 transition).
 */
export function renderRetirementPlanChartPng({
  forwardLifecycle = null,
  targetRetirementNavUsd = 1_500_000,
  expectedAnnualReturnPct = 10.0
} = {}) {
  const W = 1280;
  const H = 480;
  const cv = new RasterCanvas(W, H, [7, 11, 18], [11, 17, 27]);
  cv.strokeRoundedRect(2, 2, W - 4, H - 4, 18, [255, 255, 255], 0.08, 1.5);

  const rows = Array.isArray(forwardLifecycle?.rows) ? forwardLifecycle.rows : [];
  if (rows.length < 2) {
    cv.drawText("CONFIGURE RETIREMENT PLAN", W / 2, H / 2 - 8, C_MUTED, 2, 0.8, "center");
    return cv.toPngBuffer();
  }

  const padL = 136;
  const padR = 54;
  const padT = 36;
  const curveH = 262;
  const barTop = padT + curveH + 40;
  const barH = 92;
  const plotW = W - padL - padR;

  const projVals = rows.map((r) => Math.max(0, Number(r.projectedEndNavUsd) || 0));
  const reqVals = rows.map((r) => Math.max(0, Number(r.requiredEndNavUsd) || 0));
  const depVals = rows.map((r) => Math.max(0, Number(r.plannedDepositUsd) || 0));
  const yMax = Math.max(targetRetirementNavUsd, ...projVals, ...reqVals, 100_000) * 1.12;
  const yMin = 0;

  const xOf = (i) => padL + (i / Math.max(1, rows.length - 1)) * plotW;
  const yOf = (v) => padT + curveH - ((v - yMin) / Math.max(1, yMax - yMin)) * curveH;

  // Gridlines + Y-axis labels
  for (let t = 0; t <= 4; t += 1) {
    const v = (yMax * t) / 4;
    const y = yOf(v);
    cv.drawSegment(padL, y, padL + plotW, y, C_GRID, 1, 0.07);
    cv.drawText(fmtCompactUsd(v), padL - 14, y - 7, C_MUTED, 2, 0.9, "right");
  }

  // Vertical Phase 2 / Stop-Deposit marker lines
  const p2Year = Number(forwardLifecycle?.firstPhase2Year || 0);
  const stopYear = Number(forwardLifecycle?.firstStopYear || 0);
  const p2Idx = rows.findIndex((r) => Number(r.year) === p2Year);
  const stopIdx = rows.findIndex((r) => Number(r.year) === stopYear);

  if (p2Idx >= 0) {
    const px = xOf(p2Idx);
    cv.drawDashedPolyline([[px, padT], [px, padT + curveH]], C_AMBER, 1.8, 0.55, 7, 6);
    const p2Right = px > padL + plotW * 0.68;
    cv.drawPill(
      `P2 ${p2Year}`,
      p2Right ? px - 8 : Math.max(padL + 4, px + 8),
      padT + 4,
      C_AMBER,
      C_AMBER,
      2,
      p2Right ? "right" : "left"
    );
  }
  if (stopIdx > 0 && stopIdx !== p2Idx) {
    const sx = xOf(stopIdx);
    cv.drawDashedPolyline([[sx, padT], [sx, padT + curveH]], C_CORAL, 1.8, 0.60, 6, 5);
    const stopRight = sx > padL + plotW * 0.58;
    cv.drawPill(
      `STOP ${stopYear}`,
      stopRight ? sx - 8 : Math.max(padL + 4, sx + 8),
      padT + 38,
      C_CORAL,
      C_CORAL,
      2,
      stopRight ? "right" : "left"
    );
  }

  const projCoords = projVals.map((v, i) => [xOf(i), yOf(v)]);
  const reqCoords = reqVals.map((v, i) => [xOf(i), yOf(v)]);

  // Soft Mint area fill under Projected NAV
  cv.fillAreaUnderPolyline(projCoords, padT + curveH, C_MINT, 0.17, 0.01);

  // Amber dashed Required PV Retirement Glidepath
  cv.drawDashedPolyline(reqCoords, C_AMBER, 2.8, 0.92, 11, 7);

  // Mint glowing Projected NAV trajectory
  cv.drawPolyline(projCoords, C_MINT, 8.5, 0.16);
  cv.drawPolyline(projCoords, C_MINT, 4.0, 0.98);

  const lastProj = projCoords[projCoords.length - 1];
  const lastReq = reqCoords[reqCoords.length - 1];
  cv.drawGlowDot(lastReq[0], lastReq[1], C_AMBER, 5.2);
  cv.drawGlowDot(lastProj[0], lastProj[1], C_MINT, 6.0);

  // Clean right-side terminal callout pills (non-overlapping vertical placement)
  const expLbl = Number.isInteger(expectedAnnualReturnPct)
    ? `${expectedAnnualReturnPct}%`
    : `${Number(expectedAnnualReturnPct).toFixed(1)}%`;
  const projPillY = Math.max(padT + 4, Math.min(padT + curveH - 64, lastProj[1] - 32));
  let reqPillY = Math.max(padT + 4, Math.min(padT + curveH - 30, lastReq[1] + 8));
  if (Math.abs(reqPillY - projPillY) < 34) {
    reqPillY = projPillY + 34 <= padT + curveH - 26 ? projPillY + 34 : Math.max(padT + 2, projPillY - 34);
  }
  cv.drawPill(
    `PROJ (${expLbl}) ${fmtCompactUsd(projVals[projVals.length - 1])}`,
    padL + plotW - 14,
    projPillY,
    C_MINT,
    C_MINT,
    2,
    "right"
  );
  cv.drawPill(
    `GOAL ${fmtCompactUsd(targetRetirementNavUsd)}`,
    padL + plotW - 14,
    reqPillY,
    C_AMBER,
    C_AMBER,
    2,
    "right"
  );

  // Bottom Yearly Planned Deposit Schedule Bars
  cv.drawSegment(padL, barTop - 10, padL + plotW, barTop - 10, C_GRID, 1, 0.08);
  cv.drawSegment(padL, barTop + barH, padL + plotW, barTop + barH, C_GRID, 1.4, 0.16);
  cv.drawText("PLAN", padL - 26, barTop + barH / 2 - 7, C_MUTED, 2, 0.8, "right");

  const maxDep = Math.max(1, ...depVals);
  const firstDep = depVals[0] || maxDep;
  const barW = Math.max(12, Math.min(40, (plotW / Math.max(1, rows.length)) * 0.56));
  const labelStride = rows.length > 16 ? 3 : rows.length > 10 ? 2 : 1;

  let lastPlanLabelX = -999;
  for (let i = 0; i < rows.length; i += 1) {
    const dep = depVals[i];
    const cx = xOf(i);
    if (dep > 0) {
      const bh = Math.max(8, (dep / maxDep) * (barH - 24));
      const col = dep >= firstDep * 0.95 ? C_MINT : C_SKY;
      cv.fillRoundedRect(cx - barW / 2, barTop + barH - bh, barW, bh, 5, col, 0.84);
      const changed = i === 0 || Math.abs(dep - depVals[i - 1]) > 500;
      if (changed && cx - lastPlanLabelX >= 74) {
        cv.drawText(fmtCompactUsd(dep), cx, Math.max(barTop - 4, barTop + barH - bh - 20), col, 2, 0.95, "center");
        lastPlanLabelX = cx;
      }
    } else {
      // Zero-deposit post-cutoff stub bar
      cv.fillRoundedRect(cx - barW / 2, barTop + barH - 5, barW, 5, 2, C_SLATE, 0.7);
      if ((i === 0 || depVals[i - 1] > 0) && cx - lastPlanLabelX >= 56) {
        cv.drawText("$0", cx, barTop + barH - 26, C_CORAL, 2, 0.94, "center");
        lastPlanLabelX = cx;
      }
    }

    if (i % labelStride === 0 || i === rows.length - 1) {
      const yrLbl = rows.length > 12 ? String(rows[i].year).slice(2) : String(rows[i].year);
      const align = i === 0 ? "left" : i === rows.length - 1 ? "right" : "center";
      cv.drawText(yrLbl, cx, barTop + barH + 12, C_MUTED, 2, 0.85, align);
    }
  }

  return cv.toPngBuffer();
}
