// Ongoing Block status accent: a crisp 4-point silver/white metallic shield glint star.
import { Lights, fit, clamp, WHITE, sparkle } from "../../core/index.js";

export const meta = {
  name: "Block glint",
  desc: "Crisp metallic silver-white 4-point sparkle glinting off armored Block plating.",
  tags: ["block", "armor", "status", "puff", "one-shot", "chariot"],
  size: [20, 20],
  origin: [10, 10],
  duration: 0.45,
  loop: false,
  fps: 30,
  bg: "sky",
  options: {
    palette: ["#4a4f59", "#787f8c", "#a3a9b5", "#c9ccd4", "#e3e6ed", "#f2f4f8", "#ffffff"],
    seed: 31,
  },
};

export function create(o) {
  const C = fit(o.palette, 7);
  const lights = new Lights();
  lights.add(0, 0, 12, C[4], 0.3, 0.25);

  let t = 0;
  return {
    update(dt) {
      t += dt;
      lights.update(dt);
    },
    draw(p) {
      const u = clamp(t / meta.duration);
      const env = u < 0.28 ? u / 0.28 : (1 - u) / 0.72;
      if (env > 0.05) {
        const reach = Math.max(1, Math.round(5.5 * env));
        sparkle(p, 0, 0, reach, WHITE, C[3], 0.35 * env);
        if (env > 0.55) {
          p.dot(-1, -1, C[5], env * 0.8);
          p.dot(1, 1, C[5], env * 0.8);
          p.dot(-1, 1, C[3], env * 0.6);
          p.dot(1, -1, C[3], env * 0.6);
        }
      }
      lights.draw(p);
    },
  };
}
