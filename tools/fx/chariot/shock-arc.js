// Ongoing Shock status puff: a compact jagged yellow/white lightning arc that snaps
// across a few cells, forks briefly, and pops out with tiny electric sparks.
import { Particles, Lights, P, Rng, fit, WHITE } from "../../core/index.js";

export const meta = {
  name: "Shock arc",
  desc: "Compact electric crackle: a jagged pixel lightning arc snaps and vanishes with bright sparks.",
  tags: ["shock", "electric", "status", "puff", "one-shot", "chariot"],
  size: [28, 28],
  origin: [14, 14],
  duration: 0.35,
  loop: false,
  fps: 30,
  bg: "sky",
  options: {
    palette: ["#4a3b08", "#a88714", "#d9bc26", "#f2e04a", "#fff180", "#fff9bd", "#ffffff"],
    seed: 17,
  },
};

function drawSeg(p, x0, y0, x1, y1, col, coreCol) {
  const steps = Math.max(1, Math.ceil(Math.hypot(x1 - x0, y1 - y0) * 2));
  for (let i = 0; i <= steps; i++) {
    const u = i / steps;
    const x = x0 + (x1 - x0) * u;
    const y = y0 + (y1 - y0) * u;
    p.px(x, y, coreCol);
    p.px(x + 1, y, col);
  }
}

function buildBolt(R, x0, y0, x1, y1, segs, jitter) {
  const pts = [[x0, y0]];
  for (let i = 1; i < segs; i++) {
    const u = i / segs;
    pts.push([
      x0 + (x1 - x0) * u + R.range(-jitter, jitter),
      y0 + (y1 - y0) * u + R.range(-jitter, jitter),
    ]);
  }
  pts.push([x1, y1]);
  return pts;
}

export function create(o) {
  const C = fit(o.palette, 7);
  const R = new Rng(o.seed);
  const ps = new Particles({ rng: R, sparks: [WHITE, C[5], C[3], C[2]] });
  const lights = new Lights();
  lights.add(0, 0, 16, C[3], 0.45, 0.22);

  const angle = R.range(-0.6, 0.6);
  const len = R.range(6, 9);
  const ax = Math.cos(angle) * len;
  const ay = Math.sin(angle) * len;
  const mainBolt = buildBolt(R, -ax, -ay, ax, ay, 5, 3.2);
  const forkStart = mainBolt[2];
  const forkBolt = buildBolt(R, forkStart[0], forkStart[1], forkStart[0] + R.range(-6, 6), forkStart[1] + R.range(-6, 6), 3, 2.0);
  const flickerBolt = buildBolt(R, -ax * 0.9, -ay * 0.9, ax * 0.9, ay * 0.9, 5, 3.6);

  for (let i = 0; i < 6; i++) {
    const a = R.range(0, Math.PI * 2);
    const sp = R.range(35, 95);
    ps.spawn(P.SPARK, R.range(-3, 3), R.range(-3, 3), Math.cos(a) * sp, Math.sin(a) * sp, R.range(0.12, 0.28), WHITE, 1);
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
      if (t < 0.2) {
        const bolt = t < 0.09 ? mainBolt : flickerBolt;
        const bright = t < 0.12;
        const outer = bright ? C[3] : C[2];
        const core = bright ? WHITE : C[4];
        for (let i = 0; i < bolt.length - 1; i++) {
          drawSeg(p, bolt[i][0], bolt[i][1], bolt[i + 1][0], bolt[i + 1][1], outer, core);
        }
        if (t > 0.03 && t < 0.14) {
          for (let i = 0; i < forkBolt.length - 1; i++) {
            drawSeg(p, forkBolt[i][0], forkBolt[i][1], forkBolt[i + 1][0], forkBolt[i + 1][1], C[2], C[5]);
          }
        }
      }
      ps.draw(p, "front");
      lights.draw(p);
    },
  };
}
