import { PLAYER_SPEED, HIT_RADIUS } from './players.js';
import { interceptPoint, ballComingTo } from './aim.js';

// ============================================================
// ANCHOR — the hook point between a player and the incoming ball.
// As soon as the AI (teammate or opponent) touches the ball and sends it
// to a player, that player's ANCHOR RADAR switches on — while the ball is
// still going up. The anchor sits on the spot where the ball will be
// playable and its colour follows the ball's flight:
//
//   green   ball going up or still high: hook it now for the best touch
//   orange  ball coming down: the touch gets less precise, rare errors
//   red     ball low, about to reach the player: played at the limit,
//           errors likely
//
// The colour comes from the PHASE: how much of the flight, from the AI's
// touch to the moment the ball reaches contact height at the anchor, has
// already gone by. Distance only caps it: a spot the player cannot reach
// in time is red, one they only just make is at best orange.
// The human locks the colour by pressing the touch button (hooking early,
// on green, pays); the AI locks it after its reaction time.
// The DIFFICULTY level moves the thresholds and the error rates.
// Pure logic: js/view/aimView.js draws the anchor.
// ============================================================

export const GRADES = ['green', 'orange', 'red'];

/**
 * Difficulty levels.
 *   green / orange  share of the flight (0 at the AI's touch, 1 at contact
 *                   height) up to which the anchor is green, then orange;
 *                   past `orange` it is red
 *   err             multiplier of the human's error chance per grade
 *   aiReact         AI reaction time before it reads the ball (s)
 *   aiErr           multiplier of the AI's error chance
 */
export const DIFFICULTY = {
  easy:   { label: 'FACILE',    green: 0.55, orange: 0.85, err: 0.5, aiReact: 0.32, aiErr: 1.6 },
  normal: { label: 'NORMALE',   green: 0.45, orange: 0.75, err: 1.0, aiReact: 0.20, aiErr: 1.0 },
  hard:   { label: 'DIFFICILE', green: 0.35, orange: 0.65, err: 1.5, aiReact: 0.08, aiErr: 0.5 },
};
const LEVELS = Object.keys(DIFFICULTY);
let level = 'normal';
/** Current difficulty level name ('easy' | 'normal' | 'hard'). */
export function getDifficulty() { return level; }
export function setDifficulty(name) { if (DIFFICULTY[name]) level = name; return level; }
/** Next level, wrapping around (easy → normal → hard → easy). */
export function cycleDifficulty() { return setDifficulty(LEVELS[(LEVELS.indexOf(level) + 1) % LEVELS.length]); }

/**
 * What each grade does to a touch, before the difficulty multiplier:
 *   q       multiplier of the touch quality
 *   spread  multiplier of how far the ball strays from the target
 *   err     chance of a mistake (shank: the ball goes wild)
 */
export const GRADE_EFFECT = {
  green:  { q: 1.0,  spread: 1.0, err: 0.0 },
  orange: { q: 0.72, spread: 1.5, err: 0.07 },
  red:    { q: 0.4,  spread: 2.2, err: 0.3 },
};

/** Part of the run the arms cover: the player only has to get this close. */
const REACH_SHARE = 0.6;
/** Running pace used for the estimate (a little under top speed). */
const RUN_PACE = PLAYER_SPEED * 0.9;
/** Reaching the spot takes more than this share of the time left: tight, at best orange. */
const TIGHT_REACH = 0.7;

const RANK = { green: 0, orange: 1, red: 2 };
const worse = (a, b) => (RANK[a] >= RANK[b] ? a : b);

/** Colour for a share of the flight (0 touch … 1 contact) at the current difficulty. */
export function gradeFor(phase) {
  const d = DIFFICULTY[level];
  return phase <= d.green ? 'green' : phase <= d.orange ? 'orange' : 'red';
}

/**
 * Anchor of `p` on the ball right now (no state change).
 * @param {'bump'|'set'|'auto'} mode contact height used for the anchor
 * @param {number} flown seconds since the touch that sent the ball
 * @returns {{ x:number, z:number, t:number, phase:number, rising:boolean, grade:string }}
 *   t: seconds until the ball reaches contact height; phase: share of the
 *   flight gone by
 */
export function readAnchor(p, ball, mode = 'auto', flown = 0) {
  const ip = interceptPoint(ball, mode);
  const rising = ball.vy > 0;
  const phase = flown / Math.max(1e-3, flown + ip.t);
  let grade = gradeFor(phase);
  // distance caps the colour
  const run = Math.max(0, Math.hypot(ip.x - p.x, ip.z - p.z) - HIT_RADIUS * REACH_SHARE) / RUN_PACE;
  if (run > ip.t) grade = 'red';
  else if (run > ip.t * TIGHT_REACH) grade = worse(grade, 'orange');
  return { x: ip.x, z: ip.z, t: ip.t, phase, rising, grade };
}

/**
 * Contact height the anchor is read at before any button is pressed: the
 * one the smart button would pick — a fast ball is received with the
 * platform (bump), a soft one is played overhead.
 */
function previewMode(ball) {
  return Math.hypot(ball.vx, ball.vz) > 5.0 ? 'bump' : 'auto';
}

/** Identity of the touch that sent the ball: a new touch, a new anchor. */
function touchKey(ball) {
  return `${ball.lastSide}:${ball.touches}:${ball.lastToucher?.name ?? '-'}`;
}

/**
 * Keep `p.anchor` up to date (call every frame for every player).
 * While the ball is coming to `p` the anchor follows the ball; its grade is
 * live until it is locked — by the human pressing a touch button (see
 * lockAnchor), or by the AI once its reaction time has passed.
 */
export function trackAnchor(p, ball, court, dt, isAI) {
  if (!ballComingTo(p, ball, court)) { p.anchor = null; return; }
  const key = touchKey(ball);
  const mode = p.aim?.mode ?? previewMode(ball);
  const a = p.anchor && p.anchor.key === key ? p.anchor : (p.anchor = { key, age: 0, locked: null });
  a.age += dt;
  const now = readAnchor(p, ball, mode, a.age);
  Object.assign(a, { x: now.x, z: now.z, t: now.t, phase: now.phase, rising: now.rising });
  if (isAI && !a.locked && a.age >= DIFFICULTY[level].aiReact) a.locked = now.grade;
  a.grade = a.locked ?? now.grade;
}

/** Lock the anchor's grade now (the human hooks the ball); returns the grade. */
export function lockAnchor(p, ball, mode = 'auto') {
  if (!p.anchor || p.anchor.key !== touchKey(ball)) p.anchor = { key: touchKey(ball), age: 0, locked: null };
  const now = readAnchor(p, ball, mode === 'auto' ? previewMode(ball) : mode, p.anchor.age);
  Object.assign(p.anchor, now);
  p.anchor.locked = now.grade;
  return now.grade;
}

/**
 * Effect of a grade on a touch at the current difficulty.
 * @param {boolean} isAI AI players use the AI error multiplier
 */
export function gradeEffect(grade, isAI = false) {
  const g = GRADE_EFFECT[grade] ?? GRADE_EFFECT.green;
  const d = DIFFICULTY[level];
  return { q: g.q, spread: g.spread, err: Math.min(0.9, g.err * (isAI ? d.aiErr : d.err)) };
}
