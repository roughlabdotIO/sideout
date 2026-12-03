import {
  PLAYER_SPEED, movePlayer, gaitVelocity, isBusy, startJump, startDive,
  startApproach, stepApproach,
} from './players.js';
import { pressAction, stepAim, aimMoveVelocity, tickTap, attackPoint } from './aim.js';
import { landingPoint } from './ball.js';
import { lockAnchor } from './anchor.js';

// ============================================================
// HUMAN CONTROL — what the player's buttons do, shared by the
// game and the shot lab. Pure logic: feedback (sound, sand) goes
// through ctx.fx, the serve is handled by the game before this.
//
//   arrows        run (forward) · shuffle sideways · backpedal (turns and runs if held)
//                 · while hooked: aim the return cursor only (body runs to intercept)
//   SPRINT held   sideways in a profile run, backward turning at once
//   BUMP/SET/AUTO hook the ball: the anchor grade (green / orange / red) at the
//                 press decides how good the touch can be · double tap = dive
//   ATTACK        three-step run-up (arrows: path, else toward the ball) and jump
//                 · again in the air = spike
//                 (pressed during the run-up: swings by itself at the right height)
// ============================================================

/** Queued swing fires once the ball is this close to the ideal contact height. */
const SWING_WINDOW = 0.1;

/**
 * @param {object} p the human-controlled player
 * @param {{ mx:number, mz:number, sprint?:boolean, bump:boolean, set:boolean, atk:boolean, auto:boolean,
 *           held:(mode:string)=>boolean }} input
 *   stick (−1..1), sprint held, button presses this frame (edges), and whether the button
 *   that opened the aim is still held
 * @param {number} dt
 * @param {{ ball:object, court:object, shots:object, canAct:boolean,
 *           fx:{ step(p:object):void, jump(p:object):void, dive(p:object):void } }} ctx
 *   canAct: the rally is on (buttons do something)
 */
export function updateHumanControl(p, input, dt, ctx) {
  const { ball, court, shots, fx } = ctx;
  const { mx, mz } = input;
  tickTap(p, dt);

  // --- body: run-up, planted aiming, or free running ---
  if (p.approach) {
    const ev = stepApproach(p, dt, court, mx, mz);   // arrows steer the run-up
    if (ev === 'step') fx.step(p);
    else if (ev === 'jump') fx.jump(p);
  } else if (p.aim) {
    p.backT = 0;
    const mv = aimMoveVelocity(p, ball);
    movePlayer(p, mv.vx, mv.vz, dt, court);
    if (mv.arrived) p.gait = 'idle';
    stepAim(p, ball, court, mx, mz, dt, input.held(p.aim.mode));
  } else if (p.air) {
    movePlayer(p, mx * PLAYER_SPEED * 0.3, mz * PLAYER_SPEED * 0.3, dt, court);
  } else {
    // footwork: forward run, side shuffle or sprint, backpedal or turn-and-run
    const v = gaitVelocity(p, mx, mz, !!input.sprint, dt);
    movePlayer(p, v.vx, v.vz, dt, court);
  }
  p.cool = Math.max(0, p.cool - dt);

  // --- swing queued during the run-up: hit when the ball reaches the hand ---
  if (p.swingQueued) {
    if (!p.air && !p.approach) p.swingQueued = false;   // landed without a chance
    else if (p.air && p.cool <= 0) {
      const dist = Math.hypot(ball.x - p.x, ball.z - p.z);
      const ideal = p.jumpH + 2.2;
      const inWindow = ball.live && dist < 1.35 && ball.y > 1.4 && ball.y < p.jumpH + 3.2;
      if (inWindow && (ball.y <= ideal + SWING_WINDOW || p.jumpV < -1)) {
        p.swingQueued = false;
        shots.trySpike(p, mx, mz);
      }
    }
  }

  if (!ctx.canAct) return;
  if (!(input.bump || input.set || input.atk || input.auto)) return;

  // during the run-up only the swing can be queued
  if (p.approach) {
    if (input.atk || input.auto) p.swingQueued = true;
    return;
  }
  if (p.cool > 0 || isBusy(p)) return;

  if (p.air) {
    if (input.atk || input.auto) { p.swingQueued = false; shots.trySpike(p, mx, mz); }
    return;
  }

  if (input.atk) {
    startApproach(p, attackPoint(p, ball, court), { mx, mz });   // arrows pick the path
    fx.step(p);                                    // first (left) foot pushes off
    return;
  }

  const mode = input.bump ? 'bump' : input.set ? 'set' : 'auto';
  const r = pressAction(p, ball, court, mode);
  if (r === 'aim') {
    p.aim.grade = lockAnchor(p, ball, mode);         // hooking early, on green, pays
  } else if (r === 'dive') {
    startDive(p, landingPoint(ball));
    fx.dive(p);
  } else if (r === 'none') {
    // smart button with nothing to receive: a standing jump near the net / under a high ball
    const dist = Math.hypot(ball.x - p.x, ball.z - p.z);
    if (mode === 'auto' && (Math.abs(p.z - court.centerZ) < 3.8 || (ball.y > 2.3 && dist < 1.6))) {
      if (startJump(p)) fx.jump(p);
    } else {
      p.cool = 0.12;   // swung at nothing
    }
  }
}
