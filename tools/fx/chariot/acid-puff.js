// Ongoing Acid status puff: bubbling bright-green acid globes that swell, pop into rings,
// and leave a faint lime vapor rising off the surface.
import { Particles, Lights, P, Rng, fit, clamp, WHITE } from "../../core/index.js";

export const meta = {
  name: "Acid puff",
  desc: "Compact acid status sizzle: toxic green bubbles swell and pop with faint lime mist.",
  tags: ["acid", "status", "puff", "one-shot", "chariot"],
  size: [24, 24],
  origin: [12, 12],
  duration: 0.6,
  loop: false,
  fps: 30,
  bg: "sky",
  options: {
    palette: ["#1e3b14", "#3c7a21", "#68b52e", "#9be04a", "#c4f576", "#e4ffad", "#f7ffdb", "#ffffff"],
    seed: 11,
  },
};

function bubble(p, cx, cy, r, C, alpha) {
  const ir = Math.ceil(r);
  for (let dy = -ir; dy <= ir; dy++) {
    for (let dx = -ir; dx <= ir; dx++) {
      const d = Math.hypot(dx, dy);
      if (d > r) continue;
      const edge = d > r - 1.05;
      const hi = dx < 0 && dy < 0 && d < r * 0.65;
      const col = hi ? C[6] : edge ? (dy < 0 ? C[4] : C[1]) : C[3];
      p.dot(cx + dx, cy + dy, col, alpha);
    }
  }
}

export function create(o) {
  const C = fit(o.palette, 8);
  const R = new Rng(o.seed);
  const ps = new Particles({ rng: R, sparks: [C[6], C[4], C[3], C[2]], haze: C[3] });
  const lights = new Lights();
  lights.add(0, -1, 14, C[3], 0.35, 0.45);

  const bubbles = [];
  for (let i = 0; i < 4; i++) {
    bubbles.push({
      x: R.range(-5, 5),
      y: R.range(-2, 4),
      rise: R.range(6, 13),
      rMax: R.range(1.8, 3.0),
      born: i * 0.055,
      popAt: R.range(0.24, 0.38) + i * 0.055,
    });
  }
  for (let i = 0; i < 5; i++) {
    ps.spawn(
      P.VAPOUR,
      R.range(-4, 4),
      R.range(-2, 2),
      R.range(-8, 8),
      -R.range(10, 20),
      R.range(0.35, 0.55),
      C[3],
      R.range(1.6, 2.6),
      R.range(0.02, 0.14),
    );
  }

  let t = 0;
  return {
    update(dt) {
      t += dt;
      ps.update(dt);
      lights.update(dt);
    },
    draw(p) {
      ps.draw(p, "back");
      for (const b of bubbles) {
        const age = t - b.born;
        if (age < 0) continue;
        const y = b.y - b.rise * age;
        if (t < b.popAt) {
          const grow = clamp(age / 0.14);
          bubble(p, b.x, y, Math.max(1.0, b.rMax * (0.45 + 0.55 * grow)), C, 1);
        } else {
          const popAge = t - b.popAt;
          if (popAge < 0.12) {
            const k = popAge / 0.12;
            p.ring(b.x, y, b.rMax + k * 2.5, 1, k < 0.45 ? WHITE : C[5], 1 - k);
          }
        }
      }
      ps.draw(p, "front");
      lights.draw(p);
    },
  };
}
