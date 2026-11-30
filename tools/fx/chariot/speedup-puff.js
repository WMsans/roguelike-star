// Ongoing Speedup status puff: crisp cyan upward-pointing pixel chevrons rising off a sped-up body.
import { Lights, Rng, fit, clamp, WHITE } from "../../core/index.js";

export const meta = {
  name: "Speedup puff",
  desc: "Crisp cyan upward chevrons and wind streaks rising off a hasted part or hull.",
  tags: ["speedup", "haste", "status", "puff", "one-shot", "chariot"],
  size: [20, 24],
  origin: [10, 14],
  duration: 0.5,
  loop: false,
  fps: 30,
  bg: "sky",
  options: {
    palette: ["#124d47", "#1f8c82", "#34b8ab", "#4fd6c4", "#8ef2e4", "#ccfff7", "#ffffff"],
    seed: 23,
  },
};

function upChevron(p, cx, cy, halfW, col, tipCol, alpha) {
  p.dot(cx, cy, tipCol, alpha);
  for (let d = 1; d <= halfW; d++) {
    p.dot(cx - d, cy + d, col, alpha);
    p.dot(cx + d, cy + d, col, alpha);
  }
}

export function create(o) {
  const C = fit(o.palette, 7);
  const R = new Rng(o.seed);
  const lights = new Lights();
  lights.add(0, -2, 12, C[3], 0.25, 0.35);

  const chevrons = [
    { x: R.range(-2, 2), y0: 4, rise: 13, w: 3, born: 0.0, life: 0.36 },
    { x: R.range(-4, 0), y0: 6, rise: 12, w: 2, born: 0.08, life: 0.34 },
    { x: R.range(1, 4), y0: 5, rise: 11, w: 2, born: 0.14, life: 0.32 },
  ];

  let t = 0;
  return {
    update(dt) {
      t += dt;
      lights.update(dt);
    },
    draw(p) {
      for (const ch of chevrons) {
        const age = t - ch.born;
        if (age < 0 || age > ch.life) continue;
        const u = age / ch.life;
        const alpha = clamp(Math.min(u * 5, (1 - u) * 2.5));
        const y = ch.y0 - ch.rise * u;
        upChevron(p, ch.x, y, ch.w, u < 0.5 ? C[3] : C[2], u < 0.35 ? WHITE : C[5], alpha);
        if (u < 0.65) {
          p.dot(ch.x, y + 3, C[4], alpha * 0.65);
        }
      }
      lights.draw(p);
    },
  };
}
