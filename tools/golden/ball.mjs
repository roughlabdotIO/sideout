// ============================================================
// GOLDEN DATA — ball physics as the JS version computes it.
// The Godot tests (godot/tests/test_ball.gd) check that the GDScript
// port gives the same numbers.
//
//   node --experimental-detect-module tools/golden/ball.mjs > godot/tests/golden/ball.json
//
// Only deterministic quantities are saved: spin, float wobble and the
// net-cord bounce use Math.random and are left out.
// ============================================================

const root = new URL('../../js/logic/', import.meta.url);
const { createBall, launchBall, landingPoint, stepBall } = await import(new URL('ball.js', root));
const { createCourt, netCrossEvent } = await import(new URL('court.js', root));
const { COURT_TYPE, sideCourtCenterX } = await import(new URL('constants.js', root));

const main = createCourt(COURT_TYPE.MAIN, { id: 'main' });
const side = createCourt(COURT_TYPE.SIDE, { id: 'side-right', centerX: sideCourtCenterX(1, main) });
const courts = { main, side };
const DT = 1 / 60;

function ballAt(s) {
  const b = createBall(1);
  Object.assign(b, { x: 0, y: 1, z: 0, vx: 0, vy: 0, vz: 0, live: true }, s);
  return b;
}
const state = (b) => [b.x, b.y, b.z, b.vx, b.vy, b.vz];

// ---------- landingPoint ----------
const landing = [
  { y: 1.0, vx: 0, vy: 8, vz: -6, x: 0, z: 6 },
  { y: 2.8, vx: 1.5, vy: 3, vz: -14, x: -1, z: 7.5 },
  { y: 3.1, vx: -2, vy: -6, vz: -18, x: 2, z: 1 },
  { y: 0.6, vx: 0, vy: 11, vz: 0, x: 0.5, z: -3 },
  { y: 2.0, vx: 0.3, vy: 0, vz: 4, x: 30, z: -2 },
].map((s) => ({ ball: s, expect: landingPoint(ballAt(s)) }));

// ---------- launchBall ----------
const launch = [
  { ball: { y: 1.0, x: 0, z: 6.5 }, px: 0, pz: 6.5, tx: 1.5, tz: -5, vyUp: 7, hard: false, power: 1, inherit: 0 },
  { ball: { y: 3.0, x: -1, z: 1 }, px: -1, pz: 1, tx: 2, tz: -6, vyUp: -2, hard: true, power: 1, inherit: 0 },
  { ball: { y: 0.8, vx: 3, vz: 9 }, px: 0, pz: 5, tx: -1, tz: 2, vyUp: 9, hard: false, power: 1, inherit: 0.3 },
  { ball: { y: 0.8, vx: -2, vz: -7 }, px: 0, pz: 5, tx: -1, tz: 2, vyUp: 9, hard: false, power: 1, inherit: 0.3 },
  { ball: { y: 1.1 }, px: 0, pz: 4, tx: 0.5, tz: -6, vyUp: 6, hard: false, power: 0.8, inherit: 0 },
  { ball: { y: 0.1 }, px: 2, pz: 3, tx: 2, tz: 3, vyUp: 5, hard: false, power: 1, inherit: 0 },
].map((c) => {
  const b = ballAt(c.ball);
  launchBall(b, c.px, c.pz, c.tx, c.tz, c.vyUp, c.hard, c.power, c.inherit);
  return { ...c, expect: { vx: b.vx, vy: b.vy, vz: b.vz } };
});

// ---------- full flights, frame by frame ----------
function flight(name, court, start, shot, steer = 0, aftertouch = 0) {
  const b = ballAt(start);
  launchBall(b, shot.px, shot.pz, shot.tx, shot.tz, shot.vyUp, false, shot.power ?? 1, 0);
  b.aftertouch = aftertouch;
  const predicted = landingPoint(b);
  const frames = [];
  for (let i = 0; i < 900 && b.live; i++) {
    const ev = stepBall(b, DT, courts[court], steer);
    frames.push({ s: state(b), net: ev.net, landed: ev.landed });
  }
  return { name, court, start, shot, steer, aftertouch, predicted, frames };
}

const flights = [
  flight('serve-clears-net', 'main', { y: 1.0, x: 0, z: 6.5 }, { px: 0, pz: 6.5, tx: 1.5, tz: -5, vyUp: 7 }),
  flight('spike-down', 'main', { y: 3.0, x: -1, z: 1 }, { px: -1, pz: 1, tx: 2, tz: -6, vyUp: -2 }),
  flight('low-into-net', 'main', { y: 0.7, x: 0, z: 4 }, { px: 0, pz: 4, tx: 0, tz: -4, vyUp: 2 }),
  flight('outside-antenna', 'main', { y: 1.0, x: 4.5, z: 5 }, { px: 4.5, pz: 5, tx: 4.6, tz: -5, vyUp: 3 }),
  flight('own-side-set', 'main', { y: 0.8, x: 1, z: 5 }, { px: 1, pz: 5, tx: 0, tz: 2, vyUp: 9 }),
  flight('side-court-serve', 'side', { y: 1.0, x: side.centerX, z: 6.5 }, { px: side.centerX, pz: 6.5, tx: side.centerX - 1, tz: -4, vyUp: 7 }),
  flight('aftertouch-right', 'main', { y: 1.0, x: 0, z: 6.5 }, { px: 0, pz: 6.5, tx: 0, tz: -5, vyUp: 7 }, 1, 0.55),
];

// ---------- netCrossEvent ----------
const netCross = [
  [0.1, -0.1, 0, 2.5, -1, DT, 'main'],
  [0.1, -0.1, 0, 2.1, -1, DT, 'main'],
  [0.1, -0.1, 0, 1.2, -1, DT, 'main'],
  [0.1, -0.1, 4.5, 1.2, -1, DT, 'main'],
  [-0.05, 0.08, -1, 2.05, 2, DT, 'main'],
  [3, 2, 0, 1, 0, DT, 'main'],
  [0, -0.1, 0, 1, 0, DT, 'main'],
  [0.1, -0.1, side.centerX + 1, 2.1, -1, DT, 'side'],
].map(([prevZ, z, x, y, vy, dt, court]) => ({
  args: { prevZ, z, x, y, vy, dt, court },
  expect: netCrossEvent(prevZ, z, x, y, vy, dt, courts[court]),
}));

const courtsOut = Object.fromEntries(Object.entries(courts).map(([k, c]) => [k, { centerX: c.centerX, centerZ: c.centerZ }]));
console.log(JSON.stringify({ dt: DT, courts: courtsOut, landing, launch, flights, netCross }, null, 1));
