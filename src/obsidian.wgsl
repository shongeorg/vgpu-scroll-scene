// Scroll-driven WebGPU background for the vgpu demo site.
// Uniforms are explicit (vgpu rule): JS sets every field by name.

struct Params {
  time: f32,
  scroll: f32,
  mouse: vec2f,
  texel: vec2f,
  pulse: f32,
}

@group(0) @binding(0) var<uniform> params: Params;

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

fn hash31(p: vec3f) -> f32 {
  var q = fract(p * 0.3183099 + vec3f(0.1, 0.2, 0.3));
  q *= 17.0;
  return fract(q.x * q.y * q.z * (q.x + q.y + q.z));
}

fn noise3(p: vec3f) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);

  let n000 = hash31(i + vec3f(0.0, 0.0, 0.0));
  let n100 = hash31(i + vec3f(1.0, 0.0, 0.0));
  let n010 = hash31(i + vec3f(0.0, 1.0, 0.0));
  let n110 = hash31(i + vec3f(1.0, 1.0, 0.0));
  let n001 = hash31(i + vec3f(0.0, 0.0, 1.0));
  let n101 = hash31(i + vec3f(1.0, 0.0, 1.0));
  let n011 = hash31(i + vec3f(0.0, 1.0, 1.0));
  let n111 = hash31(i + vec3f(1.0, 1.0, 1.0));

  let nx00 = mix(n000, n100, u.x);
  let nx10 = mix(n010, n110, u.x);
  let nx01 = mix(n001, n101, u.x);
  let nx11 = mix(n011, n111, u.x);
  let nxy0 = mix(nx00, nx10, u.y);
  let nxy1 = mix(nx01, nx11, u.y);
  return mix(nxy0, nxy1, u.z);
}

fn fbm(p: vec3f) -> f32 {
  var v = 0.0;
  var a = 0.55;
  var q = p;
  for (var i = 0; i < 4; i = i + 1) {
    v += a * noise3(q);
    q = q * 2.05 + vec3f(7.3, 2.1, 4.9);
    a *= 0.52;
  }
  return v;
}

fn hash21(p: vec2f) -> f32 {
  var q = fract(p * vec2f(123.34, 456.21));
  q += dot(q, q + 45.32);
  return fract(q.x * q.y);
}

fn rot2(v: vec2f, a: f32) -> vec2f {
  let c = cos(a);
  let s = sin(a);
  return vec2f(c * v.x - s * v.y, s * v.x + c * v.y);
}

fn palette(t: f32, scroll: f32) -> vec3f {
  let x = fract(t);
  // A: magenta/cyan/amber (obsidian). B: cyan/mint. C: blue/lime. D: warm mint/peach.
  let a0 = vec3f(0.08, 0.78, 1.00);
  let a1 = vec3f(0.40, 0.28, 1.00);
  let a2 = vec3f(1.00, 0.20, 0.70);
  let a3 = vec3f(1.00, 0.60, 0.20);

  let b0 = vec3f(0.10, 0.95, 0.95);
  let b1 = vec3f(0.20, 0.55, 1.00);
  let b2 = vec3f(0.45, 1.00, 0.70);
  let b3 = vec3f(0.95, 0.95, 0.65);

  let c0 = vec3f(0.25, 0.55, 1.00);
  let c1 = vec3f(0.15, 0.90, 0.85);
  let c2 = vec3f(0.70, 1.00, 0.45);
  let c3 = vec3f(0.98, 0.85, 0.55);

  let d0 = vec3f(0.62, 0.95, 0.84);
  let d1 = vec3f(0.35, 0.78, 1.00);
  let d2 = vec3f(1.00, 0.78, 0.62);
  let d3 = vec3f(0.98, 0.92, 0.72);

  let w1 = 1.0 - smoothstep(0.0, 0.38, scroll);
  let w2 = smoothstep(0.0, 0.35, scroll) * (1.0 - smoothstep(0.35, 0.68, scroll));
  let w3 = smoothstep(0.35, 0.68, scroll) * (1.0 - smoothstep(0.68, 1.0, scroll));
  let w4 = smoothstep(0.68, 1.0, scroll);

  let p0 = a0 * w1 + b0 * w2 + c0 * w3 + d0 * w4;
  let p1 = a1 * w1 + b1 * w2 + c1 * w3 + d1 * w4;
  let p2 = a2 * w1 + b2 * w2 + c2 * w3 + d2 * w4;
  let p3 = a3 * w1 + b3 * w2 + c3 * w3 + d3 * w4;

  var col = mix(p0, p1, smoothstep(0.0, 0.25, x));
  col = mix(col, p2, smoothstep(0.25, 0.5, x));
  col = mix(col, p3, smoothstep(0.5, 0.75, x));
  col = mix(col, p0, smoothstep(0.75, 1.0, x));
  return col;
}

fn sdTorus(p: vec3f, t: vec2f) -> f32 {
  let q = vec2f(length(p.xz) - t.x, p.y);
  return length(q) - t.y;
}

// ---------------------------------------------------------------------------
// Scene SDF
// ---------------------------------------------------------------------------

fn blobSdf(p: vec3f, scroll: f32) -> f32 {
  let t = params.time;
  // Morph: sphere -> flatter flowing lens as scroll increases.
  let flatten = mix(1.0, 0.48, smoothstep(0.15, 0.85, scroll));
  var q = p;
  q.y *= 1.0 / max(flatten, 0.25);
  q.x += sin(t * 0.35 + scroll * 2.0) * 0.08 * smoothstep(0.2, 0.9, scroll);

  let n1 = noise3(q * 1.45 + vec3f(0.0, t * 0.32, t * 0.21));
  let n2 = noise3(q * 3.10 - vec3f(t * 0.24, 0.0, t * 0.18));
  let wave = sin(q.x * 4.2 + t * 1.7) * sin(q.y * 4.0 - t * 1.3) * sin(q.z * 4.4 + t * 1.1);
  let disp = 0.12 * (n1 - 0.5) + 0.045 * (n2 - 0.5) + 0.018 * wave;
  let radius = 0.98 + disp + 0.06 * params.pulse - 0.08 * smoothstep(0.55, 1.0, scroll);
  return (length(q) - radius) * 0.62;
}

fn ringsSdf(p: vec3f, scroll: f32) -> f32 {
  let t = params.time;
  let fade = 1.0 - smoothstep(0.18, 0.72, scroll);
  let lift = smoothstep(0.2, 0.9, scroll) * 0.35;

  let xz = rot2(p.xz, t * 0.24 + 0.4);
  let q0 = vec3f(xz.x, p.y - lift, xz.y);
  let xy = rot2(q0.xy, 0.55 + sin(t * 0.27) * 0.16);
  let q = vec3f(xy.x, xy.y, q0.z);
  let a = sdTorus(q, vec2f(1.72 + 0.05 * sin(t * 0.9), 0.030));
  let b = sdTorus(q, vec2f(2.12 + 0.06 * sin(t * 0.6 + 2.0), 0.018));

  let xz2 = rot2(p.xz, -t * 0.18);
  let q1 = vec3f(xz2.x, p.y - lift, xz2.y);
  let yz = rot2(q1.yz, 1.15 + sin(t * 0.2) * 0.2);
  let q2 = vec3f(q1.x, yz.x, yz.y);
  let c = sdTorus(q2, vec2f(1.92, 0.014));

  let d = min(min(a, b), c);
  // Push rings away as they fade so they don't clip.
  return d + (1.0 - fade) * 1.5;
}

const FLOOR_Y: f32 = -1.45;

fn terrain(p: vec3f, scroll: f32) -> f32 {
  let t = params.time;
  let waveAmp = 0.02 + 0.22 * smoothstep(0.25, 0.95, scroll);
  let hills = sin(p.x * 1.2 + t * 0.35) * cos(p.z * 0.9 - t * 0.28) * waveAmp;
  let ripples = sin(length(p.xz) * 2.4 - t * 1.1) * 0.04 * smoothstep(0.15, 0.75, scroll);
  let micro = fbm(vec3f(p.xz * 0.7, t * 0.08)) * 0.10 * smoothstep(0.4, 1.0, scroll);
  return FLOOR_Y + hills + ripples + micro;
}

fn map(p: vec3f, scroll: f32) -> vec2f {
  let dBlob = blobSdf(p, scroll);
  let dRings = ringsSdf(p, scroll);
  let dFloor = p.y - terrain(p, scroll);
  var res = vec2f(dBlob, 1.0);
  if (dRings < res.x) {
    res = vec2f(dRings, 2.0);
  }
  if (dFloor < res.x) {
    res = vec2f(dFloor, 3.0);
  }
  return res;
}

fn calcNormal(p: vec3f, scroll: f32) -> vec3f {
  let e = vec2f(1.0, -1.0) * 0.0018;
  let n =
    e.xyy * map(p + e.xyy, scroll).x +
    e.yyx * map(p + e.yyx, scroll).x +
    e.yxy * map(p + e.yxy, scroll).x +
    e.xxx * map(p + e.xxx, scroll).x;
  return normalize(n);
}

// ---------------------------------------------------------------------------
// Lighting / environment
// ---------------------------------------------------------------------------

fn skyBase(dir: vec3f, scroll: f32) -> vec3f {
  let y = dir.y;
  let horizon = exp(-abs(y) * (4.5 + 2.0 * (1.0 - scroll)));

  let topA = vec3f(0.010, 0.016, 0.050);
  let topB = vec3f(0.012, 0.035, 0.060);
  let topC = vec3f(0.028, 0.030, 0.070);
  let topD = vec3f(0.030, 0.055, 0.060);

  let botA = vec3f(0.003, 0.004, 0.012);
  let botB = vec3f(0.002, 0.010, 0.018);
  let botC = vec3f(0.008, 0.010, 0.022);
  let botD = vec3f(0.010, 0.020, 0.024);

  let w1 = 1.0 - smoothstep(0.0, 0.38, scroll);
  let w2 = smoothstep(0.0, 0.35, scroll) * (1.0 - smoothstep(0.35, 0.68, scroll));
  let w3 = smoothstep(0.35, 0.68, scroll) * (1.0 - smoothstep(0.68, 1.0, scroll));
  let w4 = smoothstep(0.68, 1.0, scroll);

  let top = topA * w1 + topB * w2 + topC * w3 + topD * w4;
  let bot = botA * w1 + botB * w2 + botC * w3 + botD * w4;
  var col = mix(bot, top, smoothstep(-0.4, 0.85, y));

  col += palette(0.72 + 0.10 * y, scroll) * horizon * (0.06 + 0.06 * smoothstep(0.2, 0.9, scroll));
  col += vec3f(0.05, 0.11, 0.30) * horizon * 0.45 * (1.0 - 0.4 * scroll);
  return col;
}

fn environment(dir: vec3f, scroll: f32) -> vec3f {
  var col = skyBase(dir, scroll);

  let keyDir = normalize(vec3f(0.55 + params.mouse.x * 0.9, 0.65 - params.mouse.y * 0.35, 0.45));
  let key = pow(max(dot(dir, keyDir), 0.0), 96.0);
  col += vec3f(1.0, 0.84, 0.64) * key * 2.2;

  let rimDir = normalize(vec3f(-0.75, 0.15, -0.55));
  let rim = pow(max(dot(dir, rimDir), 0.0), 28.0);
  col += palette(0.58 + 0.1 * sin(params.time * 0.2), scroll) * rim * (0.7 + params.pulse * 1.8);

  let stripDir = normalize(vec3f(-0.2, 0.9, -0.25));
  let strip = pow(max(dot(dir, stripDir), 0.0), 320.0);
  col += vec3f(0.95, 0.95, 1.0) * strip * 2.6;

  return col;
}

fn shadeBlob(p: vec3f, n: vec3f, rd: vec3f, scroll: f32) -> vec3f {
  let ndv = max(dot(n, -rd), 0.0);
  let fres = pow(1.0 - ndv, 4.2);
  let refl = reflect(rd, n);

  let film = palette(0.04 + 0.34 * ndv + 0.22 * n.y + params.time * 0.03 + 0.10 * n.x + scroll * 0.18, scroll);
  let body = mix(vec3f(0.006, 0.008, 0.026), film, 0.06 + 0.88 * fres);
  var col = body * (0.72 + 0.55 * ndv) + environment(refl, scroll) * (0.14 + 1.05 * fres);

  let swirl = noise3(p * 2.9 + vec3f(0.0, params.time * 0.22, params.time * 0.31));
  let vein = smoothstep(0.60, 0.82, swirl);
  col += palette(0.08 + 0.66 * swirl + params.time * 0.02 + scroll * 0.2, scroll) * vein * vein * (0.30 + 0.55 * ndv) * 0.18;

  let ldir = normalize(vec3f(0.55 + params.mouse.x * 0.9, 0.65 - params.mouse.y * 0.35, 0.45));
  let h = normalize(ldir - rd);
  let spec = pow(max(dot(n, h), 0.0), 220.0);
  col += vec3f(1.0, 0.92, 0.82) * spec * 2.8;

  let wrap = max((dot(n, ldir) + 0.35) / 1.35, 0.0);
  col += palette(0.42 + 0.15 * n.y + scroll * 0.25, scroll) * wrap * 0.07;

  col += palette(0.60 + 0.1 * ndv + scroll * 0.15, scroll) * fres * params.pulse * 1.8;
  return col;
}

fn shadeRing(p: vec3f, n: vec3f, rd: vec3f, scroll: f32) -> vec3f {
  let angle = atan2(p.z, p.x);
  let hue = palette(0.02 + angle * 0.22 + params.time * 0.05 + p.y * 0.12 + scroll * 0.2, scroll);
  let facing = 0.35 + 0.65 * abs(dot(n, rd));
  let fade = 1.0 - smoothstep(0.15, 0.75, scroll);
  return hue * hue * (0.9 + params.pulse * 1.4) * facing * (0.35 + 0.65 * fade);
}

fn gridLine(p: vec2f, scale: f32) -> f32 {
  let c = p * scale;
  let g = abs(fract(c - 0.5) - 0.5);
  let d = min(g.x, g.y);
  return 1.0 - smoothstep(0.0, 0.03, d);
}

fn shadeFloor(p: vec3f, rd: vec3f, scroll: f32) -> vec3f {
  let dist = length(p - vec3f(0.0, p.y, 0.0));
  let fade = exp(-dist * (0.16 - 0.04 * scroll));
  let fine = gridLine(p.xz, 1.0);
  let coarse = gridLine(p.xz, 0.2);
  let contour = 1.0 - smoothstep(0.0, 0.04, abs(fract((p.y + 1.45) * 5.0) - 0.5));
  let terrainLines = contour * smoothstep(0.35, 0.95, scroll) * 0.5;

  let gridCol = mix(
    palette(0.08 + p.x * 0.03 + params.time * 0.04, scroll),
    palette(0.56 + p.z * 0.02 - params.time * 0.03, scroll),
    0.5 + 0.5 * sin(p.x * 0.28 + p.z * 0.21 + params.time * 0.35)
  );
  let gridGlow = (fine * 0.24 + coarse * 0.72 + terrainLines) * fade;

  let n = normalize(vec3f(
    -(terrain(p + vec3f(0.02, 0.0, 0.0), scroll) - terrain(p - vec3f(0.02, 0.0, 0.0), scroll)) * 0.8,
    1.0,
    -(terrain(p + vec3f(0.0, 0.0, 0.02), scroll) - terrain(p - vec3f(0.0, 0.0, 0.02), scroll)) * 0.8
  ));
  let ndv = max(dot(n, -rd), 0.0);
  let fres = pow(1.0 - ndv, 4.0);
  let refl = reflect(rd, n);

  let pool = 1.0 / (0.55 + length(p.xz) * length(p.xz) * 0.75);

  var col = vec3f(0.003, 0.004, 0.010);
  col += gridCol * gridGlow * (0.28 + params.pulse * 0.75);
  col += environment(refl, scroll) * (0.04 + fres * (0.28 + 0.25 * scroll));
  col += palette(0.60 + 0.06 * sin(params.time * 0.3) + scroll * 0.15, scroll) * pool * (0.05 + 0.14 * fres + params.pulse * 0.22);

  let fog = 1.0 - exp(-dist * 0.032);
  col = mix(col, skyBase(rd, scroll) * 0.85, fog);
  return col;
}

fn aces(x: vec3f) -> vec3f {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3f(0.0), vec3f(1.0));
}

@fragment
fn fs_main(@location(0) uv: vec2f) -> @location(0) vec4f {
  let res = 1.0 / params.texel;
  let aspect = res.x / res.y;
  let scroll = clamp(params.scroll, 0.0, 1.0);
  let m = clamp(params.mouse, vec2f(-1.0), vec2f(1.0));

  // Camera shifts with scroll: closer hero shot -> wider, slightly higher view.
  let yaw = m.x * 0.55 + sin(params.time * 0.11) * 0.07 + scroll * 0.35;
  let pitch = 0.14 + m.y * 0.22 + sin(params.time * 0.17) * 0.03 + scroll * 0.10;
  let dist = 4.45 + scroll * 1.15;
  let ro = vec3f(sin(yaw) * cos(pitch), sin(pitch) + scroll * 0.25, cos(yaw) * cos(pitch)) * dist;
  let focus = vec3f(0.0, 0.04 - scroll * 0.10, 0.0);
  let ww = normalize(focus - ro);
  let uu = normalize(cross(ww, vec3f(0.0, 1.0, 0.0)));
  let vv = cross(uu, ww);

  let p = vec2f((uv.x * 2.0 - 1.0) * aspect, (1.0 - uv.y * 2.0) * 0.62);
  let rd = normalize(p.x * uu + p.y * vv + (1.55 - scroll * 0.12) * ww);

  var t = 0.0;
  var hit = false;
  var mat = 0.0;
  var glow = vec3f(0.0);

  for (var i = 0; i < 96; i = i + 1) {
    let pos = ro + rd * t;
    let r = map(pos, scroll);
    glow += palette(0.56 + params.time * 0.05 + t * 0.02 + scroll * 0.2, scroll) * exp(-r.x * 9.0) * 0.00055 * (1.0 + params.pulse * 1.2);
    if (r.x < 0.0016) {
      hit = true;
      mat = r.y;
      break;
    }
    t += max(r.x, 0.006);
    if (t > 44.0) {
      break;
    }
  }

  let tca = max(-dot(ro, rd), 0.0);
  let occ = ro + rd * tca;
  let d2 = dot(occ, occ);
  let aura = palette(0.60 + 0.08 * sin(params.time * 0.35) + scroll * 0.2, scroll) * (0.0035 + params.pulse * 0.025) / (0.55 + d2 * 2.0);
  let auraVis = clamp((t - tca) * 1.6 + 0.55, 0.0, 1.0);
  glow += aura * auraVis;

  var col = vec3f(0.0);

  if (!hit) {
    col = skyBase(rd, scroll) * 0.85 + glow;
  } else {
    let pos = ro + rd * t;
    var n = vec3f(0.0, 1.0, 0.0);
    if (mat < 2.5) {
      n = calcNormal(pos, scroll);
    }

    if (mat < 1.5) {
      col = shadeBlob(pos, n, rd, scroll);
    } else if (mat < 2.5) {
      col = shadeRing(pos, n, rd, scroll);
    } else {
      col = shadeFloor(pos, rd, scroll);
    }
    col += glow * (0.85 + 0.35 * params.pulse);
  }

  // Gentle color grade per section.
  let gradeA = vec3f(1.0, 0.96, 1.02);
  let gradeB = vec3f(0.92, 1.0, 1.02);
  let gradeC = vec3f(0.96, 1.02, 0.96);
  let gradeD = vec3f(1.02, 1.0, 0.95);
  let g1 = 1.0 - smoothstep(0.0, 0.38, scroll);
  let g2 = smoothstep(0.0, 0.35, scroll) * (1.0 - smoothstep(0.35, 0.68, scroll));
  let g3 = smoothstep(0.35, 0.68, scroll) * (1.0 - smoothstep(0.68, 1.0, scroll));
  let g4 = smoothstep(0.68, 1.0, scroll);
  let grade = gradeA * g1 + gradeB * g2 + gradeC * g3 + gradeD * g4;
  col *= grade;

  col = aces(col * 0.95);
  let vig = 1.0 - smoothstep(0.35, 1.45, length((uv - 0.5) * vec2f(1.0, 1.05) * 2.0));
  col *= 0.55 + 0.45 * vig;
  col = pow(max(col, vec3f(0.0)), vec3f(1.0 / 2.2));

  let pix = uv / params.texel;
  let grain = (hash21(pix + fract(params.time) * 61.0) - 0.5) / 255.0;
  col += grain;

  return vec4f(col, 1.0);
}
