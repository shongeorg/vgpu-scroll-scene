// Headless render of the scroll scene shader — no browser needed.
// Renders several scroll positions, checks pixel facts, and writes PNG previews.
//
//   node scripts/render.ts

import assert from "node:assert/strict";
import { mkdirSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { PNG } from "pngjs";
import { resolveShader } from "@vgpu/wgsl/runtime";
import { prepareShader } from "@vgpu/wgsl/prepare";
import { effect, init, target } from "vgpu/node";

const entry = fileURLToPath(new URL("../src/obsidian.wgsl", import.meta.url));
const resolved = await resolveShader({ entry });
const prepared = prepareShader(resolved, entry);

const width = 960;
const height = 540;
const gpu = await init();
const output = target(gpu, { size: [width, height], format: "rgba8unorm" });
const scene = effect(gpu, prepared, {
  label: "scroll-scene",
  set: { params: { time: 2.4, scroll: 0, mouse: [0.35, 0.1], texel: [1 / width, 1 / height], pulse: 0.2 } },
});

mkdirSync(fileURLToPath(new URL("../artifacts", import.meta.url)), { recursive: true });

const pixelAt = (pixels: Uint8Array, x: number, y: number) => {
  const i = (y * width + x) * 4;
  return [pixels[i]!, pixels[i + 1]!, pixels[i + 2]!] as const;
};
const luma = (c: readonly [number, number, number]) => 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];
const mean = (pixels: Uint8Array) => {
  let sum = 0;
  for (let i = 0; i < pixels.length; i += 4) sum += (pixels[i]! + pixels[i + 1]! + pixels[i + 2]!) / 3;
  return sum / (width * height);
};

async function render(scroll: number, name: string) {
  scene.set({ params: { time: 2.4, scroll, mouse: [0.35, 0.1], texel: [1 / width, 1 / height], pulse: 0.2 } });
  scene.draw(output);
  const pixels = await output.color.read({ mipLevel: 0, region: "all" });

  // Opaque.
  for (let i = 3; i < pixels.length; i += 4) assert.equal(pixels[i], 255, `alpha must be opaque (${name})`);

  const png = new PNG({ width, height });
  png.data.set(pixels);
  writeFileSync(fileURLToPath(new URL(`../artifacts/${name}.png`, import.meta.url)), PNG.sync.write(png));
  return pixels;
}

const p0 = await render(0.0, "scroll-0");
const p1 = await render(0.45, "scroll-1");
const p2 = await render(1.0, "scroll-2");

// Center stays interesting / bright on hero.
let maxLuma0 = 0;
for (let y = Math.floor(height * 0.2); y < height * 0.8; y++) {
  for (let x = Math.floor(width * 0.25); x < width * 0.75; x++) {
    maxLuma0 = Math.max(maxLuma0, luma(pixelAt(p0, x, y)));
  }
}
assert.ok(maxLuma0 > 150, `hero should have a bright highlight, got ${maxLuma0.toFixed(1)}`);

// Corners remain dark (background).
const corner = luma(pixelAt(p0, 8, 8));
assert.ok(corner < 110, `top-left corner should stay dark, got ${corner.toFixed(1)}`);

// Scroll actually changes the image.
let diff01 = 0;
let diff12 = 0;
for (let i = 0; i < p0.length; i += 4) {
  diff01 += Math.abs(p0[i]! - p1[i]!) + Math.abs(p0[i + 1]! - p1[i + 1]!) + Math.abs(p0[i + 2]! - p1[i + 2]!);
  diff12 += Math.abs(p1[i]! - p2[i]!) + Math.abs(p1[i + 1]! - p2[i + 1]!) + Math.abs(p1[i + 2]! - p2[i + 2]!);
}
const pxCount = width * height * 3;
const meanDiff01 = diff01 / pxCount;
const meanDiff12 = diff12 / pxCount;
assert.ok(meanDiff01 > 5, `scroll 0->0.45 should visibly change the frame (mean channel diff ${meanDiff01.toFixed(2)})`);
assert.ok(meanDiff12 > 5, `scroll 0.45->1 should visibly change the frame (mean channel diff ${meanDiff12.toFixed(2)})`);

gpu.dispose();

console.log(`ok — ${width}x${height}`);
console.log(`     hero max luma ${maxLuma0.toFixed(1)}, corner luma ${corner.toFixed(1)}`);
console.log(`     mean channel diff: 0->0.45 = ${meanDiff01.toFixed(2)}, 0.45->1 = ${meanDiff12.toFixed(2)}`);
console.log("     wrote artifacts/scroll-0.png, scroll-1.png, scroll-2.png");
