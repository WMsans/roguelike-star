// Ongoing Slow status puff: heavy magenta downward-pointing pixel chevrons and sinking wisps.
import { Lights, Rng, fit, clamp } from "../../core/index.js";

export const meta = {
  name: "Slow puff",
  desc: "Heavy magenta downward chevrons and sinking wisps weighing down a slowed part or hull.",
  tags: ["slow", "status", "puff", "one-shot", "chariot"],
  size: [20, 24],
  origin: [10, 10],
  duration: 0.6,
  loop: false,
  fps: 30,
  bg: "sky",
  options: {
    palette: ["#3d1830", "#6e2c57", "#994b7d", "#c070a0", "#de99c2", "#f5c9e3", "#ffffff"],
    seed: 29,
  },
};

function downChevron(p, cx, cy, halfW, col, tipCol, alpha) {
  p.dot(cx, cy, tipCol, alpha);
  for (let d = 1; d <= halfW; d++) {
    p.dot(cx - d, cy - d, col, alpha);
    p.dot(cx + d, cy - d, col, alpha);
  }
}

export function create(o) {
  const C = fit(o.palette, 7);
  const R = new Rng(o.seed);
  const lights = new Lights();
  lights.add(0, 2, 12, C[3], 0.25, 0.45);

  const chevrons = [
    { x: R.range(-2, 2), y0: -4, drop: 11, w: 3, born: 0.0, life: 0.44 },
    { x: R.range(-4, -1), y0: -5, drop: 10, w: 2, born: 0.1, life: 0.42 },
    { x: R.range(1, 4), y0: -3, drop: 9, w: 2, born: 0.18, life: 0.38 },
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
        const alpha = clamp(Math.min(u * 4, (1 - u) * 2.2));
        const y = ch.y0 + ch.drop * u;
        downChevron(p, ch.x, y, ch.w, u < 0.6 ? C[3] : C[1], u < 0.45 ? C[5] : C[3], alpha);
        if (u > 0.15 && u < 0.8) {
          p.dot(ch.x, y - 3, C[2], alpha * 0.6);
        }
      }
      lights.draw(p);
    },
  };
}
