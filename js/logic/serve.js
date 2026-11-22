import { BALL_G, launchBall, makeFloat } from './ball.js';
import { startJump, JUMP_V } from './players.js';

// ============================================================
// SERVE — four serve types with toss → (optional jump) → charged hit.
// Selection (Z / ZZ / ZZZ / C) and A-hold live in the game; this module
// owns the toss flight, contact window, charge and the strike physics.
// ============================================================

export const SERVE_TYPE = {
  STAND_FLOAT: 'standFloat',
  JUMP_FLOAT: 'jumpFloat',
  JUMP_SPIN: 'jumpSpin',
  SKYBALL: 'skyball',
};

/** Window after a Z tap to accept another tap (1 / 2 / 3 → type). */
export const SERVE_TAP_WINDOW = 0.35;
/** Hold A this long for a full-power serve (s). */
export const SERVE_CHARGE_TIME = 0.75;
/** Labels for HUD / toast. */
export const SERVE_LABELS = {
  standFloat: 'FLOAT · STANDING',
  jumpFloat: 'JUMP FLOAT',
  jumpSpin: 'JUMP SPIN',
  skyball: 'SKYBALL',
};

/**
 * Physics / timing profile per serve type.
 * hitIdeal: best contact height; power grows with A-charge; error grows too.
 */
const PROFILES = {
  standFloat: {
    jump: false,
    tossVy: 7.2,
    tossFwd: 0.12,
    hitYMin: 1.35, hitYMax: 2.55, hitIdeal: 1.95,
    jumpAt: 0,
    vy: 9.0,
    basePower: 0.82,
    powerRange: 0.28,
    depth: 0.55,
    float: true,
    hard: false,
    spinRate: null,
    errBase: 0.35,
    errCharge: 1.15,
  },
  jumpFloat: {
    jump: true,
    tossVy: 8.4,
    tossFwd: 0.32,
    hitYMin: 1.9, hitYMax: 3.5, hitIdeal: 2.65,
    jumpAt: 0.14,
    vy: 8.4,
    basePower: 0.86,
    powerRange: 0.3,
    depth: 0.6,
    float: true,
    hard: false,
    spinRate: null,
    errBase: 0.4,
    errCharge: 1.3,
  },
  jumpSpin: {
    jump: true,
    tossVy: 9.0,
    tossFwd: 0.48,
    hitYMin: 2.1, hitYMax: 3.7, hitIdeal: 2.85,
    jumpAt: 0.1,
    vy: 6.4,
    basePower: 0.92,
    powerRange: 0.38,
    depth: 0.72,
    float: false,
    hard: true,
    spinRate: 18,
    errBase: 0.45,
    errCharge: 1.55,
  },
  skyball: {
    jump: false,
    tossVy: 11.0,
    tossFwd: 0.08,
    hitYMin: 2.0, hitYMax: 5.0, hitIdeal: 3.3,
    jumpAt: 0,
    vy: 15.2,
    basePower: 0.72,
    powerRange: 0.22,
    depth: 0.88,
    float: false,
    hard: false,
    spinRate: 2.5,
    errBase: 0.55,
    errCharge: 1.7,
  },
};

export function serveProfile(type) {
  return PROFILES[type] || PROFILES.standFloat;
}

/** Map 1/2/3 Z-taps onto a serve type. */
export function typeFromZTaps(n) {
  if (n >= 3) return SERVE_TYPE.JUMP_SPIN;
  if (n === 2) return SERVE_TYPE.JUMP_FLOAT;
  return SERVE_TYPE.STAND_FLOAT;
}

/** Weighted random type for the AI. */
export function pickAiServeType() {
  const r = Math.random();
  if (r < 0.38) return SERVE_TYPE.STAND_FLOAT;
  if (r < 0.68) return SERVE_TYPE.JUMP_FLOAT;
  if (r < 0.90) return SERVE_TYPE.JUMP_SPIN;
  return SERVE_TYPE.SKYBALL;
}

function rnd(a) { return (Math.random() * 2 - 1) * a; }

/**
 * Z-tap accumulator while waiting to pick a serve type.
 * @returns {{ taps: number, t: number }}
 */
export function createServeSelect() {
  return { taps: 0, t: 0 };
}

/** Register a Z tap; returns the committed type when the window closes later via tick. */
export function tapServeSelect(sel) {
  sel.taps = Math.min(3, sel.taps + 1);
  sel.t = SERVE_TAP_WINDOW;
}

/**
 * Countdown the Z-tap window.
 * @returns {string|null} committed SERVE_TYPE when the window expires with taps > 0
 */
export function tickServeSelect(sel, dt) {
  if (sel.taps <= 0) return null;
  sel.t -= dt;
  if (sel.t > 0) return null;
  const type = typeFromZTaps(sel.taps);
  sel.taps = 0; sel.t = 0;
  return type;
}

export function clearServeSelect(sel) {
  sel.taps = 0; sel.t = 0;
}

/**
 * Start a toss for `type`. Ball leaves the hands; server.serve tracks the sequence.
 * @param {object} ball
 * @param {object} server
 * @param {string} type
 * @param {object} court
 */
export function beginServeToss(ball, server, type, court) {
  const prof = serveProfile(type);
  const fwd = -server.side; // toward the net / opponent
  ball.live = true;
  ball.serveFlight = true; // partner must not touch until the ball crosses the net
  ball.x = server.x;
  ball.z = server.z + fwd * 0.35;
  ball.y = 1.15;
  ball.vx = 0;
  ball.vz = fwd * prof.tossFwd * 4.5;
  ball.vy = prof.tossVy;
  ball.spin = 0; ball.spinRate = 0; ball.wobble = false;
  ball.aftertouch = 0; ball.squashT = 0; ball.hist.length = 0;

  server.serve = {
    type,
    phase: 'toss',   // toss → ready → charge → done
    t: 0,
    charge: 0,
    holding: false,
    jumped: false,
    /** Ideal contact height for this toss peak (approx). */
    hitIdeal: prof.hitIdeal,
  };
  server.poseKind = 'set';
  server.poseT = 0.35;
  server.faceA = Math.atan2(0, fwd);
  server.turnX = server.x;
  server.turnZ = court.localSideZ(-server.side, court.half * 0.5);
  return server.serve;
}

/** Clear serve state on the player (point over / cancel). */
export function clearServe(server) {
  if (server) server.serve = null;
}

/**
 * True while the tossed ball is inside the contact height band.
 */
export function inServeWindow(ball, serve) {
  if (!serve || !ball.live) return false;
  const prof = serveProfile(serve.type);
  return ball.y >= prof.hitYMin && ball.y <= prof.hitYMax;
}

/**
 * Advance toss / jump / charge. Does NOT integrate ball physics (caller runs stepBall).
 * @param {object} input { strikeDown:boolean, strikePressed:boolean, strikeReleased:boolean, aimX:number, aimZ:number }
 * @returns {'struck'|'miss'|null}
 */
export function stepServe(ball, server, court, dt, input) {
  const s = server.serve;
  if (!s || s.phase === 'done') return null;
  const prof = serveProfile(s.type);
  s.t += dt;

  // auto jump for jump serves
  if (prof.jump && !s.jumped && s.t >= prof.jumpAt) {
    if (startJump(server)) {
      // a touch more height than a standing jump for jump serves
      server.jumpV = JUMP_V * 1.08;
      s.jumped = true;
      server.poseKind = 'idle';
      server.poseT = 0;
    }
  }

  // cock the arm while waiting for the ball to come into range
  if (s.phase === 'toss' && inServeWindow(ball, s)) {
    s.phase = 'ready';
    if (!server.air) {
      server.poseKind = 'spikeHit';
      server.poseT = 0.5;
    }
  }

  // A pressed while in window → start charging
  if ((s.phase === 'ready' || s.phase === 'charge') && inServeWindow(ball, s)) {
    if (input.strikePressed || (input.strikeDown && s.phase === 'ready')) {
      s.phase = 'charge';
      s.holding = true;
    }
  }

  if (s.phase === 'charge' && s.holding) {
    if (input.strikeDown) {
      s.charge = Math.min(1, s.charge + dt / SERVE_CHARGE_TIME);
      // auto-fire at full charge
      if (s.charge >= 1) {
        strikeServe(ball, server, court, input.aimX || 0, input.aimZ || 0);
        return 'struck';
      }
    }
    if (input.strikeReleased) {
      strikeServe(ball, server, court, input.aimX || 0, input.aimZ || 0);
      return 'struck';
    }
  }

  // ball already past the window without a hit, or landed
  if (!ball.live) return 'miss';
  if (ball.vy < 0 && ball.y < prof.hitYMin && s.phase !== 'charge') {
    // falling through the bottom of the window with no contact
    if (s.phase === 'ready' || s.phase === 'toss') return 'miss';
  }
  return null;
}

/**
 * Fire the serve toward the opponent half.
 * @param {number} aimX stick −1..1 (lateral)
 * @param {number} aimZ stick −1..1 (depth bias: − toward deep for USA)
 */
export function strikeServe(ball, server, court, aimX = 0, aimZ = 0) {
  const s = server.serve;
  if (!s) return;
  const prof = serveProfile(s.type);
  const charge = s.charge;
  const timing = Math.max(0.15, 1 - Math.abs(ball.y - prof.hitIdeal) / Math.max(0.4, (prof.hitYMax - prof.hitYMin) * 0.5));
  const power = (prof.basePower + charge * prof.powerRange) * (0.75 + 0.25 * timing);
  const err = prof.errBase + charge * prof.errCharge * (1.15 - timing);

  // target in the opponent half
  const depth = court.half * (prof.depth + aimZ * -server.side * 0.18);
  const tx = court.centerX + aimX * (court.width / 2 - 0.6) + rnd(err * 0.55);
  const tz = court.localSideZ(-server.side, Math.max(1.2, depth + rnd(err * 0.45)));

  launchBall(ball, ball.x, ball.z, tx, tz, prof.vy, prof.hard, power, 0);
  if (prof.float) makeFloat(ball);
  else if (prof.spinRate != null) {
    ball.spinRate = prof.spinRate * Math.sign(ball.vx || rnd(1) || 1) * (0.85 + Math.random() * 0.3);
    ball.wobble = false;
  }

  server.poseKind = 'spikeHit';
  server.poseT = 0.32;
  server.turnX = tx; server.turnZ = tz;
  server.faceA = Math.atan2(-(tx - server.x), -(tz - server.z));
  s.phase = 'done';
  ball.chainQ = 0.7 + 0.2 * timing * (1 - charge * 0.3);
}

/**
 * AI: after beginServeToss, call each frame until struck/miss.
 * Auto-charges near the ideal height and releases.
 * @returns {'struck'|'miss'|null}
 */
export function stepAiServe(ball, server, court, dt) {
  const s = server.serve;
  if (!s || s.phase === 'done') return null;
  const prof = serveProfile(s.type);

  // fake input: start holding when close to ideal on the way down (or up for skyball)
  const nearIdeal = Math.abs(ball.y - prof.hitIdeal) < 0.35;
  const descending = ball.vy < 0.5;
  const wantHit = inServeWindow(ball, s) && (s.type === SERVE_TYPE.SKYBALL
    ? ball.y > prof.hitIdeal - 0.2
    : (descending && nearIdeal));

  const input = {
    strikeDown: s.phase === 'charge' || wantHit,
    strikePressed: s.phase !== 'charge' && wantHit,
    strikeReleased: false,
    aimX: rnd(0.35),
    aimZ: rnd(0.25),
  };
  // AI holds briefly then releases
  if (s.phase === 'charge') {
    s._aiHold = (s._aiHold || 0) + dt;
    const holdFor = 0.15 + Math.random() * 0.35;
    if (s._aiHold >= holdFor || s.charge >= 0.55 + Math.random() * 0.4) {
      input.strikeDown = false;
      input.strikeReleased = true;
    }
  }
  return stepServe(ball, server, court, dt, input);
}

/** Gravity used by toss (same as ball). Exposed for tests/lab. */
export { BALL_G as SERVE_G };
