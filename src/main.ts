import { clock, effect, frameLoop, init, surface } from "vgpu";
import obsidianShader from "./obsidian.wgsl";

const canvasEl = document.getElementById("scene");
if (!(canvasEl instanceof HTMLCanvasElement)) {
  throw new Error("Canvas #scene not found");
}
const canvas: HTMLCanvasElement = canvasEl;

const statusDot = document.getElementById("status-dot");
const statusText = document.getElementById("status-text");
const fpsEl = document.getElementById("fps");
const rendererEl = document.getElementById("renderer");
const fallback = document.getElementById("fallback");
const fallbackReason = document.getElementById("fallback-reason");
const sceneNameEl = document.getElementById("scene-name");
const navDots = Array.from(document.querySelectorAll<HTMLButtonElement>(".nav-dot"));
const panels = Array.from(document.querySelectorAll<HTMLElement>(".panel[data-section]"));

function setStatus(kind: "loading" | "ok" | "error", text: string): void {
  if (statusText) statusText.textContent = text;
  if (statusDot instanceof HTMLElement) {
    statusDot.classList.toggle("ok", kind === "ok");
    statusDot.classList.toggle("err", kind === "error");
  }
}

function showFallback(reason: string): void {
  if (fallbackReason) fallbackReason.textContent = reason;
  if (fallback instanceof HTMLElement) fallback.hidden = false;
  setStatus("error", "WebGPU недоступний");
}

function hasWebGPU(): boolean {
  return typeof navigator !== "undefined" && typeof navigator.gpu !== "undefined";
}

const mouseTarget = { x: 0.35, y: 0.12 };
const mouse = { x: 0.35, y: 0.12 };
let pulse = 0;

function updatePointer(clientX: number, clientY: number): void {
  const rect = window.innerWidth > 0 ? { width: window.innerWidth, height: window.innerHeight } : { width: 1, height: 1 };
  const nx = (clientX / Math.max(rect.width, 1)) * 2 - 1;
  const ny = (clientY / Math.max(rect.height, 1)) * 2 - 1;
  mouseTarget.x = Math.max(-1, Math.min(1, nx));
  mouseTarget.y = Math.max(-1, Math.min(1, ny));
}

window.addEventListener("pointermove", (event) => {
  updatePointer(event.clientX, event.clientY);
});

window.addEventListener("pointerdown", (event) => {
  updatePointer(event.clientX, event.clientY);
  pulse = 1;
});

window.addEventListener("keydown", (event) => {
  if (event.code === "Space" && (event.target as HTMLElement | null)?.tagName !== "BUTTON" && (event.target as HTMLElement | null)?.tagName !== "A") {
    pulse = 1;
  }
});

// --- Scroll tracking -------------------------------------------------------
let scrollTarget = 0;
let scrollValue = 0;
let activeSection = 0;

const sectionNames = ["obsidian", "aurora", "terrain", "portal"];

function clamp01(v: number): number {
  return Math.max(0, Math.min(1, v));
}

function updateScrollTarget(): void {
  const doc = document.documentElement;
  const maxScroll = Math.max(doc.scrollHeight - window.innerHeight, 1);
  scrollTarget = clamp01(window.scrollY / maxScroll);
}

function setActiveSection(index: number): void {
  if (index === activeSection) return;
  activeSection = index;
  navDots.forEach((dot, i) => {
    const on = i === index;
    dot.classList.toggle("is-active", on);
    if (on) dot.setAttribute("aria-current", "true");
    else dot.removeAttribute("aria-current");
  });
  if (sceneNameEl) sceneNameEl.textContent = sectionNames[index] ?? "scene";
}

const sectionObserver = new IntersectionObserver(
  (entries) => {
    // Pick the most visible intersecting section.
    let bestIndex = activeSection;
    let bestRatio = 0;
    for (const entry of entries) {
      if (!entry.isIntersecting) continue;
      const idx = Number((entry.target as HTMLElement).dataset.section ?? "0");
      if (entry.intersectionRatio >= bestRatio) {
        bestRatio = entry.intersectionRatio;
        bestIndex = idx;
      }
    }
    // Also do a fallback based on scroll position (handles fast scrolls).
    if (bestRatio < 0.1) {
      const mid = window.scrollY + window.innerHeight * 0.45;
      for (const panel of panels) {
        const r = panel.getBoundingClientRect();
        const top = r.top + window.scrollY;
        const bottom = top + r.height;
        if (mid >= top && mid < bottom) {
          bestIndex = Number(panel.dataset.section ?? "0");
          break;
        }
      }
    }
    setActiveSection(bestIndex);
  },
  { threshold: [0.15, 0.35, 0.55, 0.75] },
);

for (const panel of panels) sectionObserver.observe(panel);

window.addEventListener("scroll", updateScrollTarget, { passive: true });
window.addEventListener("resize", updateScrollTarget);

navDots.forEach((dot) => {
  dot.addEventListener("click", () => {
    const idx = Number(dot.dataset.index ?? "0");
    const panel = panels.find((p) => Number(p.dataset.section) === idx);
    panel?.scrollIntoView({ behavior: "smooth", block: "start" });
  });
});

updateScrollTarget();
setActiveSection(0);

async function main(): Promise<void> {
  if (!hasWebGPU()) {
    showFallback(
      "Цей браузер не надає navigator.gpu. Спробуй Chrome/Edge 113+ або запусти Chrome з --enable-unsafe-webgpu (на Linux часто потрібно).",
    );
    return;
  }

  let gpu: Awaited<ReturnType<typeof init>>;
  try {
    gpu = await init();
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    showFallback(`Не вдалося ініціалізувати WebGPU-адаптер: ${message}`);
    console.error(error);
    return;
  }

  const adapterName = gpu.device.adapterInfo as
    | { description?: string; vendor?: string; architecture?: string }
    | undefined;
  const label =
    adapterName?.description || adapterName?.architecture || adapterName?.vendor || "WebGPU device";
  if (rendererEl) rendererEl.textContent = label;
  setStatus("ok", "WebGPU активний");

  const canvasSurface = surface(gpu, canvas, {
    dpr: [1, 2],
    clearColor: [0.02, 0.03, 0.05, 1],
  });

  const scene = effect(gpu, obsidianShader, {
    label: "scroll-scene",
    set: {
      params: {
        time: 0,
        scroll: 0,
        mouse: [mouse.x, mouse.y],
        texel: canvasSurface.texelSize,
        pulse: 0,
      },
    },
  });

  canvasSurface.onResize(() => {
    scene.set({ params: { texel: canvasSurface.texelSize } });
  });

  const time = clock(gpu);
  let fpsFrames = 0;
  let fpsLast = performance.now();
  let lastFrame = performance.now();

  frameLoop(gpu, (frame) => {
    const now = performance.now();
    const dt = Math.min((now - lastFrame) / 1000, 0.05);
    lastFrame = now;

    // Smooth pointer and scroll (frame-rate independent).
    const follow = 1 - Math.exp(-dt * 7);
    const scrollFollow = 1 - Math.exp(-dt * 5);
    mouse.x += (mouseTarget.x - mouse.x) * follow;
    mouse.y += (mouseTarget.y - mouse.y) * follow;
    scrollValue += (scrollTarget - scrollValue) * scrollFollow;
    pulse *= Math.exp(-dt * 2.8);

    scene.set({
      params: {
        time: time.time,
        scroll: scrollValue,
        mouse: [mouse.x, mouse.y],
        pulse,
      },
    });
    frame.pass(canvasSurface, scene);

    fpsFrames += 1;
    if (now - fpsLast >= 500) {
      const fps = Math.round((fpsFrames * 1000) / (now - fpsLast));
      if (fpsEl) fpsEl.textContent = `${fps} fps`;
      fpsFrames = 0;
      fpsLast = now;
    }
  });

  console.info("[vgpu demo] scroll-scene running", { adapter: label, texel: canvasSurface.texelSize });
}

main().catch((error) => {
  const message = error instanceof Error ? error.message : String(error);
  showFallback(`Помилка запуску: ${message}`);
  console.error(error);
});
