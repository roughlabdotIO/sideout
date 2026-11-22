import { HIT_RADIUS, REACH_GROUND, WINDUP, PLAYER_SPEED, faceAngle } from './players.js';
import { isOnCourtSide, courtSideAtZ } from './court.js';
import { landingPoint, BALL_G } from './ball.js';

// ============================================================
// AIM — radar hook + natural run to intercept.
// Pressing an action near the clean zone "hooks" the landing radar:
// the body runs to the intercept point while the stick aims the
// return cursor. Outside the zone the touch is still possible but
// dirty (low quality). Dive on double-tap is unchanged.
// ============================================================

/** Cursor speed while an arrow is held (world units / s). */
export const AIM_SPEED = 9;
/** Holding the action button this long charges a full-height touch (s). */
export const CHARGE_TIME = 0.8;
/** Upward launch speed multiplier: quick tap → full charge. */
const LIFT_MIN = 0.8, LIFT_MAX = 1.35;

/**
 * How much higher than the shot's base arc the ball is sent for a given charge.
 * @param {number} [charge] 0..1; undefined (no aim, e.g. AI) → base arc (1)
 */
export function liftFor(charge) {
  return charge === undefined ? 1 : LIFT_MIN + (LIFT_MAX - LIFT_MIN) * charge;
}

/** Give up aiming after this long without a contact (s). */
export const AIM_TIMEOUT = 3.5;
/** Radius of the clean-hook zone around the intercept (world units). */
export const CLEAN_ZONE = 2.35;
/** How close to the moving intercept counts as "arrived" for planting. */
const ARRIVE_DIST = 0.45;
/** Ball this close to the body = clean touch, fire right away. */
const SWEET_SPOT = 0.45;
/** Lowest playable ball height. */
const LOW_LIMIT = 0.25;
/** Cursor margin inside the lines and from the net. */
const AIM_MARGIN = 0.3;
const AIM_NET_GAP = 0.6;

/** Contact height by technical button. */
export const CONTACT_Y = { bump: 1.6, set: REACH_GROUND, auto: REACH_GROUND };

const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

/** Touches the player's team has already made on this ball. */
function teamTouches(p, ball) {
  return ball.lastSide === p.side ? ball.touches : 0;
}

/** Ball live, not just played by `p`, and on or headed for `p`'s half. */
export function ballComingTo(p, ball, court) {
  if (!ball.live || ball.lastToucher === p) return false;
  return isOnCourtSide(ball.z, p.side, court) ||
    courtSideAtZ(landingPoint(ball).z, court) === p.side;
}

/** Keep the cursor inside the half it aims at. */
function clampAim(aim, court) {
  const halfW = court.width / 2 - AIM_MARGIN;
  aim.x = clamp(aim.x, court.centerX - halfW, court.centerX + halfW);
  const depth = clamp((aim.z - court.centerZ) * aim.side, AIM_NET_GAP, court.half - AIM_MARGIN);
  aim.z = court.localSideZ(aim.side, depth);
}

/**
 * Where the ball will be when it descends through contact height for `mode`.
 * Falls back to the sand landing point if that height is never reached.
 * @returns {{ x:number, z:number, y:number, t:number }}
 */
export function interceptPoint(ball, mode = 'auto') {
  if (!ball.live) return { x: ball.x, z: ball.z, y: ball.y, t: 0 };
  const hitY = CONTACT_Y[mode] ?? REACH_GROUND;
  let best = null;
  for (let t = 0; t < 4; t += 0.02) {
    const y = ball.y + ball.vy * t - 0.5 * BALL_G * t * t;
    const vy = ball.vy - BALL_G * t;
    if (vy < 0 && y <= hitY && y > LOW_LIMIT) {
      best = {
        x: ball.x + ball.vx * t,
        z: ball.z + ball.vz * t,
        y,
        t,
      };
      break;
    }
  }
  if (best) return best;
  const lp = landingPoint(ball);
  return { x: lp.x, z: lp.z, y: 0, t: lp.t };
}

/** True when `p` stands inside the clean hook zone for this ball/mode. */
export function inCleanZone(p, ball, mode = 'auto') {
  if (!ball.live) return false;
  const ip = interceptPoint(ball, mode);
  return Math.hypot(ip.x - p.x, ip.z - p.z) <= CLEAN_ZONE;
}

/** Default return-aim spot for this touch count. */
function defaultAimTarget(p, ball, court, mode) {
  const n = teamTouches(p, ball);
  const over = n >= 2;
  const side = over ? -p.side : p.side;
  let x, depth;
  if (over) { x = court.centerX; depth = court.half * 0.55; }
  else if (n === 1) { x = p.x; depth = 1.25; }
  else { x = court.centerX + (p.x - court.centerX) * 0.3; depth = 1.8; }
  return { side, x, z: court.localSideZ(side, depth) };
}

/**
 * Hook the radar (clean) or commit a dirty attempt.
 * Sets `p.aim` with intercept tracking; body run is driven by aimMoveVelocity.
 * @param {'bump'|'set'|'auto'} mode
 * @param {boolean} clean inside the clean zone at press time
 */
export function startAim(p, ball, court, mode, clean = true) {
  const tgt = defaultAimTarget(p, ball, court, mode);
  const ip = interceptPoint(ball, mode);
  p.aim = {
    mode,
    side: tgt.side,
    x: tgt.x,
    z: tgt.z,
    t: 0,
    charge: 0,
    holding: true,
    /** Clean hook → full aim unlock; dirty → weak contact. */
    clean: !!clean,
    hooked: !!clean,
    /** Live intercept the body runs toward (updated each frame). */
    ix: ip.x,
    iz: ip.z,
    arrived: Math.hypot(ip.x - p.x, ip.z - p.z) <= ARRIVE_DIST,
  };
  clampAim(p.aim, court);
}

/** Second press within this time = double tap (dive). */
export const DOUBLE_TAP = 0.3;
/** A dive can reach a landing point up to this far away. */
export const DIVE_RANGE = 3.2;

/** The ball is coming down on `p`'s half within diving range of them. */
export function canDive(p, ball, court) {
  if (!ballComingTo(p, ball, court)) return false;
  const lp = landingPoint(ball);
  return courtSideAtZ(lp.z, court) === p.side && Math.hypot(lp.x - p.x, lp.z - p.z) <= DIVE_RANGE;
}

/** Count down the double-tap window (call every frame for the human player). */
export function tickTap(p, dt) {
  if (p.tapT > 0) p.tapT -= dt;
}

/**
 * Action button pressed on the sand.
 * - clean zone: hook radar, unlock aim, run to intercept;
 * - outside: dirty commit (still aims, but contact is punished);
 * - double tap in dive range: dive;
 * - second press while aiming: cancel.
 * @returns {'aim' | 'dive' | 'cancel' | 'none'}
 */
export function pressAction(p, ball, court, mode) {
  const doubleTap = p.tapT > 0;
  p.tapT = DOUBLE_TAP;
  if (doubleTap && canDive(p, ball, court)) {
    p.aim = null; p.tapT = 0;
    return 'dive';
  }
  if (p.aim) { p.aim = null; return 'cancel'; }
  if (!ballComingTo(p, ball, court)) return 'none';
  const clean = inCleanZone(p, ball, mode);
  startAim(p, ball, court, mode, clean);
  return 'aim';
}

/** Height at which a spike is hit, coming down (≈ jump apex + arm reach). */
const ATTACK_H = 3.3;
/** Take off this far short of the hitting point, so the ball is in front. */
const TAKEOFF_GAP = 0.4;

/**
 * Where to run up to for an attack: the spot under the ball when, coming
 * down, it reaches hitting height (stopping a little short of it). With no
 * ball to hit, straight toward the net.
 */
export function attackPoint(p, ball, court) {
  const ours = ball.live && (isOnCourtSide(ball.z, p.side, court) ||
    courtSideAtZ(landingPoint(ball).z, court) === p.side);
  if (!ours) return { x: p.x, z: court.localSideZ(p.side, 1.2) };
  let hx = null, hz = null;
  for (let t = 0; t < 3; t += 0.02) {
    const y = ball.y + ball.vy * t - 0.5 * BALL_G * t * t;
    if (ball.vy - BALL_G * t < 0 && y <= ATTACK_H) { hx = ball.x + ball.vx * t; hz = ball.z + ball.vz * t; break; }
  }
  if (hx === null) { const lp = landingPoint(ball); hx = lp.x; hz = lp.z; }
  const dx = hx - p.x, dz = hz - p.z, d = Math.hypot(dx, dz);
  if (d <= TAKEOFF_GAP) return { x: p.x, z: p.z };
  return { x: hx - dx / d * TAKEOFF_GAP, z: hz - dz / d * TAKEOFF_GAP };
}

/**
 * Body velocity while hooked: run toward the live intercept; stop when close.
 * Stick does NOT steer the body (it aims the cursor in stepAim).
 * @returns {{ vx:number, vz:number, arrived:boolean }}
 */
export function aimMoveVelocity(p, ball) {
  const a = p.aim;
  if (!a) return { vx: 0, vz: 0, arrived: true };
  const ip = interceptPoint(ball, a.mode);
  a.ix = ip.x; a.iz = ip.z;
  const dx = ip.x - p.x, dz = ip.z - p.z;
  const d = Math.hypot(dx, dz);
  if (d <= ARRIVE_DIST) {
    a.arrived = true;
    p.gait = 'idle';
    return { vx: 0, vz: 0, arrived: true };
  }
  a.arrived = false;
  // ease in: full speed far away, slow near the spot (natural plant)
  const speed = PLAYER_SPEED * Math.min(1, d / 1.4);
  const along = -dz * p.side;
  if (Math.abs(dx) > Math.abs(along) * 1.15) p.gait = 'shuffle';
  else if (along >= 0) p.gait = 'run';
  else p.gait = 'backpedal';
  return { vx: dx / d * speed, vz: dz / d * speed, arrived: false };
}

/**
 * One frame of aiming: stick moves only the return cursor; contact when
 * the ball reaches the player. Dirty aims keep the cursor but mark wAim.
 * @param {boolean} held the button that opened the aim is still down
 * @returns {'contact' | 'cancel' | null}
 */
export function stepAim(p, ball, court, mx, mz, dt, held = false) {
  const a = p.aim;
  if (!a) return null;
  a.t += dt;
  if (!held) a.holding = false;
  if (a.holding) a.charge = Math.min(1, a.charge + dt / CHARGE_TIME);

  // stick = return aim only (body is steered by aimMoveVelocity)
  a.x += mx * AIM_SPEED * dt;
  a.z += mz * AIM_SPEED * dt;
  clampAim(a, court);

  if (a.t > AIM_TIMEOUT || !ballComingTo(p, ball, court)) { p.aim = null; return 'cancel'; }
  p.faceA = faceAngle(p, ball.x, ball.z);

  const dist = Math.hypot(ball.x - p.x, ball.z - p.z);
  const bx = ball.x + ball.vx * WINDUP, bz = ball.z + ball.vz * WINDUP;
  const by = ball.y + ball.vy * WINDUP - 0.5 * BALL_G * WINDUP * WINDUP;
  const dPred = Math.hypot(bx - p.x, bz - p.z);
  const descending = ball.vy < 0 || ball.y < 1.0;
  const hitY = CONTACT_Y[a.mode] ?? REACH_GROUND;
  const inReach = dPred < HIT_RADIUS && by <= hitY && by > LOW_LIMIT &&
    descending && isOnCourtSide(ball.z, p.side, court);
  const best = dPred < SWEET_SPOT || dPred >= (a.lastPred ?? Infinity) || by < LOW_LIMIT + 0.35;
  a.lastPred = dPred;
  if (inReach && best) {
    p.windup = WINDUP; p.wKind = 'human'; p.wMode = a.mode;
    p.wAim = {
      x: a.x, z: a.z, charge: a.charge,
      clean: a.clean, dirty: !a.clean,
    };
    p.wmx = 0; p.wmz = 0;
    p.aim = null;
    return 'contact';
  }
  if (ball.y < 1.0 && dist > HIT_RADIUS * 1.6) {
    const lp = landingPoint(ball);
    if (Math.hypot(lp.x - p.x, lp.z - p.z) > HIT_RADIUS * 1.6) { p.aim = null; return 'cancel'; }
  }
  return null;
}
