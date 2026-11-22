import { makeTex, flatPlane, getShadowTex } from './textures.js';
import { approachPhase, DIVE_TIME, DOWN_TIME } from '../logic/players.js';
import { isOnCourtSide } from '../logic/court.js';

// ============================================================
// PLAYER POSE SPRITES — original big-head pixel style.
// Eyes on every face. Movement animation: the run toward the net (and the
// run back to the end line) is a four-beat cycle on the arm rig — step,
// flight, step, flight — with the arms swinging against the legs; the
// side-profile run is two frames (sideA/sideB, drawn facing right and
// mirrored for leftward movement). All legs cycle with the DISTANCE covered
// (see STEP), so the cadence follows the speed.
// Touches (bump, set, attack, block) use ARTICULATED ARMS: an armless body
// plus a left and a right arm drawn every frame from shoulder, elbow and
// hand, each gliding on its own between key positions (see ARM RIG below).
// Dives have their own stretched-out
// frames (launch, flight, slide), turned to the direction of the dive.
// ============================================================
function playerTexSet(kit, accent, shorts, skin, hair, back){
  const EYE='#161616';
  const shade=(hex,f=0.68)=>'#'+[1,3,5].map(i=>Math.round(parseInt(hex.slice(i,i+2),16)*f)
    .toString(16).padStart(2,'0')).join('');
  // FEET: always parallel, straight under the leg and no wider than it (never
  // splayed outward), in a darker skin tone so they still read as feet.
  const kitDk=shade(kit), accDk=shade(accent), shortsDk=shade(shorts), skinDk=shade(skin,0.8);
  // shared head: front (face + eyes) or nuca (hair over the head, neck hint)
  const headAt=(g,hx,hy)=>{
    g.fillStyle=hair; g.fillRect(hx+1,hy,4,1); g.fillRect(hx,hy+1,6,3);
    if(back){
      g.fillStyle=hair; g.fillRect(hx,hy+4,6,3);        // back of the head
      g.fillStyle=skin; g.fillRect(hx+1,hy+7,4,1);      // neck
    }else{
      g.fillStyle=skin; g.fillRect(hx,hy+4,6,4);        // face
      g.fillStyle=EYE;  g.fillRect(hx+1,hy+5,1,1); g.fillRect(hx+4,hy+5,1,1);
    }
  };
  const frontBody=(g)=>{
    g.fillStyle=kit;   g.fillRect(4,9,8,6);
    g.fillStyle=accent;g.fillRect(4,11,8,1);
    g.fillStyle=skin;
    g.fillRect(3,9,1,4); g.fillRect(12,9,1,4);
    g.fillRect(3,13,1,1);g.fillRect(12,13,1,1);
    g.fillStyle=shorts;g.fillRect(5,15,6,3);
  };
  const idle=makeTex(16,22,(g)=>{
    g.clearRect(0,0,16,22);
    headAt(g,5,1);frontBody(g);
    g.fillStyle=skin;  g.fillRect(6,18,1,3); g.fillRect(9,18,1,3);
    g.fillStyle=skinDk;g.fillRect(6,21,1,1); g.fillRect(9,21,1,1);
  });
  const sideHeadBody=(g,armFwd)=>{
    g.fillStyle=hair;  g.fillRect(5,1,6,1); g.fillRect(4,2,7,2); g.fillRect(4,4,2,3); // cap + back of head
    g.fillStyle=skin;  g.fillRect(6,4,6,5);                       // profile face
    g.fillStyle=EYE;   g.fillRect(10,6,1,1);                      // one eye on the leading side
    g.fillStyle=kit;   g.fillRect(5,9,6,6);
    g.fillStyle=accent;g.fillRect(5,11,6,1);
    g.fillStyle=skin;
    if(armFwd)g.fillRect(9,10,2,4); else g.fillRect(5,10,2,4);    // swinging arm
    g.fillStyle=shorts;g.fillRect(5,15,6,3);
  };
  const sideA=makeTex(16,22,(g)=>{   // stride open
    g.clearRect(0,0,16,22);
    sideHeadBody(g,true);
    g.fillStyle=skin;
    g.fillRect(5,18,2,3);  g.fillRect(9,18,2,3);   // back leg, front leg
    g.fillStyle=skinDk;                            // both feet point the way he runs
    g.fillRect(5,21,3,1);  g.fillRect(9,21,3,1);
  });
  const sideB=makeTex(16,22,(g)=>{   // legs passing
    g.clearRect(0,0,16,22);
    sideHeadBody(g,false);
    g.fillStyle=skin;
    g.fillRect(8,18,2,3);                          // planted under the body
    g.fillRect(5,17,2,2);  g.fillRect(4,19,2,1);   // trailing leg folded up behind, shin level
    g.fillStyle=skinDk;
    g.fillRect(8,21,3,1);                          // planted foot, pointing forward
    g.fillRect(4,20,2,1);                          // trailing foot, lifted, pointing forward too
  });
  const dig=makeTex(20,22,(g)=>{
    g.clearRect(0,0,20,22);
    headAt(g,7,4);
    g.fillStyle=kit;   g.fillRect(4,10,12,5);
    g.fillStyle=accent;g.fillRect(4,12,12,1);
    g.fillStyle=skin;
    g.fillRect(2,11,2,3); g.fillRect(2,14,2,1);
    g.fillRect(16,12,2,5); g.fillRect(16,17,3,2);  // hand on the sand
    g.fillStyle=shorts;
    g.fillRect(4,15,5,3); g.fillRect(11,15,5,3);
    g.fillStyle=skin;
    g.fillRect(3,18,3,3); g.fillRect(14,18,3,3);
    g.fillStyle=skinDk;
    g.fillRect(3,21,3,1); g.fillRect(14,21,3,1);
  });
  // --- dive: the body laid out along the dive, head at the top of the
  // texture (the mesh is turned to the dive direction). Prone, so both
  // teams show the back: hair, shirt, shorts, straight legs. 16x28. ---
  const proneHead=(g,y)=>{
    g.fillStyle=skin; g.fillRect(6,y,4,1);           // forehead, leading edge
    g.fillStyle=hair; g.fillRect(5,y+1,6,5);
    g.fillStyle=skin; g.fillRect(6,y+6,4,1);         // neck
  };
  const proneTrunk=(g,y)=>{
    g.fillStyle=kit;    g.fillRect(4,y,8,6);
    g.fillStyle=kitDk;  g.fillRect(4,y,1,6); g.fillRect(11,y,1,6);
    g.fillStyle=accent; g.fillRect(4,y+2,8,1);
    g.fillStyle=shorts; g.fillRect(5,y+6,6,3);
    g.fillStyle=shortsDk; g.fillRect(7,y+8,2,1);
  };
  // launch: pushing off the back leg, the other knee still tucked, arms
  // thrown forward but not yet joined
  const diveLaunch=makeTex(16,28,(g)=>{
    g.clearRect(0,0,16,28);
    g.fillStyle=skin;
    g.fillRect(4,4,1,1); g.fillRect(11,4,1,1);       // hands
    g.fillRect(4,5,1,8); g.fillRect(11,5,1,8);       // arms along the head
    proneHead(g,6); proneTrunk(g,13);
    g.fillStyle=skin;
    g.fillRect(5,22,2,3); g.fillRect(6,25,1,2);      // pushing leg, straight
    g.fillRect(6,27,1,1);
    g.fillRect(9,22,2,3);                            // other leg still folded
    g.fillStyle=skinDk; g.fillRect(9,24,2,1);
  });
  // flight: fully stretched, arms meeting in one platform ahead of the head,
  // legs straight and together
  const diveFly=makeTex(16,28,(g)=>{
    g.clearRect(0,0,16,28);
    g.fillStyle=skin;
    g.fillRect(7,0,2,2);                             // joined hands
    g.fillRect(6,2,1,1); g.fillRect(9,2,1,1);        // forearms converging
    g.fillRect(5,3,1,2); g.fillRect(10,3,1,2);
    g.fillRect(4,5,1,6); g.fillRect(11,5,1,6);       // upper arms to the shoulders
    proneHead(g,4); proneTrunk(g,11);
    g.fillStyle=skin;
    g.fillRect(5,20,2,3); g.fillRect(9,20,2,3);      // thighs
    g.fillRect(6,23,1,3); g.fillRect(9,23,1,3);      // shins
    g.fillStyle=skinDk;
    g.fillRect(6,26,1,2); g.fillRect(9,26,1,2);      // pointed feet
  });
  // slide: flat on the sand, one arm still reaching, the other bent to
  // brake, legs relaxed
  const diveSlide=makeTex(16,28,(g)=>{
    g.clearRect(0,0,16,28);
    g.fillStyle=skin;
    g.fillRect(4,2,1,9);                             // reaching arm
    g.fillRect(4,1,2,1);                             // its hand
    g.fillRect(12,11,2,1); g.fillRect(13,8,1,3);     // other arm bent, hand on the sand
    proneHead(g,4); proneTrunk(g,11);
    g.fillStyle=skin;
    g.fillRect(5,20,2,3); g.fillRect(9,20,2,3);
    g.fillRect(5,23,1,3); g.fillRect(10,23,1,3);
    g.fillStyle=skinDk;
    g.fillRect(5,26,1,1); g.fillRect(10,26,1,1);     // feet resting, straight
  });
  // --- armless bodies for the arm rig: head, shirt, shorts and legs only.
  // The two arms are drawn over/under them every frame (see ARM RIG). ---
  const body=(headY,torso,shortsR,legs,feet=[])=>makeTex(16,22,(g)=>{
    g.clearRect(0,0,16,22);
    headAt(g,5,headY);
    const [tx,ty,tw,th]=torso;
    g.fillStyle=kit;    g.fillRect(tx,ty,tw,th);
    g.fillStyle=accent; g.fillRect(tx,ty+2,tw,1);
    g.fillStyle=shorts; g.fillRect(...shortsR);
    g.fillStyle=skin;   legs.forEach(r=>g.fillRect(...r));
    g.fillStyle=skinDk; feet.forEach(r=>g.fillRect(...r));
  });
  const bodies={
    // standing, weight even
    stand:  body(1,[4,9,8,6],[5,15,6,3],[[6,18,1,3],[9,18,1,3]],[[6,21,1,1],[9,21,1,1]]),
    // game stance: knees bent, feet wide
    crouch: body(2,[3,9,10,6],[4,15,8,3],[[4,18,2,3],[10,18,2,3]],[[4,21,2,1],[10,21,2,1]]),
    // sunk under a low ball
    low:    body(3,[3,10,10,5],[4,15,8,3],[[3,18,2,2],[11,18,2,2],[4,20,2,1],[10,20,2,1]],[[4,21,2,1],[10,21,2,1]]),
    // legs pushed straight, up on the toes
    tall:   body(1,[4,9,8,6],[5,15,6,3],[[6,18,1,4],[9,18,1,4]]),
    // run-up strides: left step (right leg lifted behind), right step
    stepL:  body(1,[4,9,8,6],[5,15,6,3],[[6,18,1,3],[9,18,1,2]],[[6,21,1,1],[9,20,1,1]]),
    stepR:  body(1,[4,9,8,6],[5,15,6,3],[[9,18,1,3],[6,18,1,2]],[[9,21,1,1],[6,20,1,1]]),
    // run-up plant: dropped, knees bent, feet side by side
    load:   body(3,[4,10,8,5],[5,15,6,2],[[5,17,2,2],[9,17,2,2],[6,19,1,2],[9,19,1,2]],[[6,21,1,1],[9,21,1,1]]),
    // in the air, legs loose
    air:    body(1,[4,9,8,6],[5,15,6,3],[[6,18,1,2],[9,18,1,2]],[[6,20,1,1],[9,20,1,1]]),
    // quick side steps at the net, hands up: feet apart, feet closing
    sideA:  body(2,[3,9,10,6],[4,15,8,3],[[4,18,2,1],[3,19,2,2],[10,18,2,1],[11,19,2,2]],[[3,21,2,1],[11,21,2,1]]),
    sideB:  body(2,[3,9,10,6],[4,15,8,3],[[5,18,2,3],[9,18,2,3]],[[5,21,2,1],[9,21,2,1]]),
    // open block: stretched up, head pushed up between the arms
    stretch:body(0,[4,8,8,7],[5,15,6,3],[[6,18,1,2],[9,18,1,2]],[[6,20,1,1],[9,20,1,1]]),
    // top of the attack jump: back arched, legs trailing
    arch:   body(1,[4,9,8,6],[5,15,6,3],[[6,18,1,2],[9,19,1,2]],[[6,20,1,1],[9,21,1,1]]),
    // contact: body snapping forward
    snap:   body(1,[4,9,8,6],[5,15,6,3],[[6,18,1,3],[9,18,1,2]],[[6,21,1,1],[9,20,1,1]]),
    // coming down: legs reaching for the sand
    land:   body(1,[4,9,8,6],[5,15,6,2],[[6,17,1,4],[9,17,1,4]],[[6,21,1,1],[9,21,1,1]]),
  };
  // --- three-quarter poses: torso turned toward screen-RIGHT (mirrored for
  // left). Seen from above, the far (right) side recedes: it sits one pixel
  // higher and is shaded; the shirt stripe slants up toward it; head turned,
  // far foot set back. The near (left) arm works across toward the turn.
  const headTurned=(g,hx,hy)=>{
    g.fillStyle=hair; g.fillRect(hx+1,hy,4,1); g.fillRect(hx,hy+1,6,3);
    if(back){
      g.fillStyle=hair; g.fillRect(hx,hy+4,6,3);        // back of the head
      g.fillStyle=skin; g.fillRect(hx,hy+4,1,2);        // near ear showing
      g.fillRect(hx+2,hy+7,3,1);                        // neck, shifted with the turn
    }else{
      g.fillStyle=skin; g.fillRect(hx,hy+4,6,4);        // face in three-quarter
      g.fillStyle=hair; g.fillRect(hx,hy+4,1,3);        // far side: hair over the temple
      g.fillStyle=EYE;  g.fillRect(hx+2,hy+5,1,1); g.fillRect(hx+4,hy+5,1,1);
      g.fillStyle=skinDk; g.fillRect(hx+5,hy+5,1,2);    // nose edge toward the turn
    }
  };
  const turnedTorso=(g,top)=>{
    g.fillStyle=kit;    g.fillRect(4,top,7,6);           // near side, full width
    g.fillStyle=kitDk;  g.fillRect(11,top-1,2,6);        // far side: receding, shaded, higher
    g.fillStyle=accent; g.fillRect(4,top+2,4,1); g.fillRect(8,top+1,3,1);  // stripe slants up...
    g.fillStyle=accDk;  g.fillRect(11,top,2,1);                            // ...into the far side
  };
  // `d`: how far the hips have sunk (0 standing, 1 knees bending, 2 fully
  // loaded). The feet stay on the sand: the legs get shorter and the knees
  // push out toward the turn.
  const turnedShorts=(g,d=0)=>{
    g.fillStyle=shorts;   g.fillRect(5,15+d,5,3);
    g.fillStyle=shortsDk; g.fillRect(10,14+d,2,3);
  };
  const turnedLegs=(g,d=0,air=false)=>{
    if(air==='stepN'||air==='stepF'){                    // run-up stride: one leg planted, the other lifted
      const near=air==='stepN';
      g.fillStyle=skin;   g.fillRect(5,18,2,near?3:2);  g.fillRect(5,near?21:20,3,1);
      g.fillStyle=skinDk; g.fillRect(10,17,2,near?2:3); g.fillRect(10,near?19:20,3,1);
      return;
    }
    if(air){                                             // in the air: legs loose, feet off the sand
      g.fillStyle=skin;   g.fillRect(5,18,2,2);
      g.fillStyle=skinDk; g.fillRect(10,17,2,2); g.fillRect(5,20,3,1); g.fillRect(10,19,3,1);
      return;
    }
    const knee=d?1:0;
    g.fillStyle=skin;   g.fillRect(5,18+d,2+knee,3-d); g.fillRect(5,21,3,1);    // near leg, foot pointing with the turn
    g.fillStyle=skinDk; g.fillRect(10,17+d,2+knee,3-d); g.fillRect(10,20,3,1);  // far leg, set back, foot parallel to the near one
  };
  const readyD=makeTex(16,22,(g)=>{
    g.clearRect(0,0,16,22);
    headTurned(g,6,2);
    turnedTorso(g,9);
    g.fillStyle=skin;
    if(back){
      // from behind the hands are out front, hidden: arms hang forward at the flanks
      g.fillRect(3,10,1,3); g.fillStyle=skinDk; g.fillRect(4,13,1,1);
      g.fillRect(13,9,1,2);                                            // far arm, barely showing
    }else{
      g.fillRect(3,10,1,3); g.fillRect(4,13,2,1); g.fillRect(6,14,3,1);  // near arm reaching across the chest
      g.fillStyle=skinDk; g.fillRect(13,10,1,2); g.fillRect(12,12,1,2);  // far arm, mostly hidden
    }
    turnedShorts(g); turnedLegs(g);
  });
  const bumpD=makeTex(16,22,(g)=>{
    // platform angled toward the target: the V converges off to the side
    g.clearRect(0,0,16,22);
    if(back){
      // from behind: the platform points forward and to the turn side, so the
      // joined forearms show only where they stick out past the far shoulder
      headTurned(g,6,2);
      turnedTorso(g,9);
      g.fillStyle=skin;   g.fillRect(3,10,1,3);             // near arm going forward, into the body
      g.fillStyle=skinDk; g.fillRect(4,13,1,1);
      g.fillStyle=skin;   g.fillRect(13,8,2,1); g.fillRect(14,7,2,1);   // platform poking out, up-right
      turnedShorts(g);
      g.fillStyle=skin;   g.fillRect(5,17,2,3); g.fillRect(5,20,3,1);   // knees bent
      g.fillStyle=skinDk; g.fillRect(10,16,2,3); g.fillRect(10,19,3,1);
      return;
    }
    headTurned(g,6,1);
    turnedTorso(g,9);
    g.fillStyle=skin;
    g.fillRect(3,10,1,2); g.fillRect(4,12,1,1);           // near arm sweeps across...
    g.fillRect(5,13,2,1); g.fillRect(7,14,2,1); g.fillRect(9,15,2,1);
    g.fillStyle=skinDk; g.fillRect(13,9,1,3); g.fillRect(13,12,1,2);   // far arm drops along the side
    g.fillStyle=skin;   g.fillRect(11,15,3,2);            // ...joined hands out to the side
    turnedShorts(g); turnedLegs(g);
  });
  // armless three-quarter bodies for the arm rig (diagonal set), at the
  // same three leg levels as the straight set: standing, knees bending,
  // fully loaded. Head, shirt, shorts and knees all sink together.
  const turnedBody=(d,air=false)=>makeTex(16,22,(g)=>{
    g.clearRect(0,0,16,22);
    headTurned(g,6,2+d);
    turnedTorso(g,9+d);
    turnedShorts(g,d); turnedLegs(g,d,air);
  });
  bodies.turn=turnedBody(0); bodies.turnCrouch=turnedBody(1); bodies.turnLow=turnedBody(2);
  bodies.turnAir=turnedBody(0,true);                     // diagonal jump set, diagonal attack
  bodies.turnStepN=turnedBody(0,'stepN'); bodies.turnStepF=turnedBody(0,'stepF');   // diagonal run-up strides
  // --- side shuffle, facing the net: game stance (knees bent, hands in
  // front), feet pushing apart then closing together ---
  const shuffleTop=(g)=>{
    headAt(g,5,2);
    g.fillStyle=kit;   g.fillRect(3,9,10,6);
    g.fillStyle=accent;g.fillRect(3,11,10,1);
    g.fillStyle=skin;
    g.fillRect(2,10,1,3); g.fillRect(13,10,1,3);
    g.fillRect(3,13,2,2); g.fillRect(11,13,2,2);
    g.fillStyle=shorts;g.fillRect(4,15,8,3);
  };
  const shuffleA=makeTex(16,22,(g)=>{   // feet apart
    g.clearRect(0,0,16,22);
    shuffleTop(g);
    g.fillStyle=skin;
    g.fillRect(4,18,2,1); g.fillRect(3,19,2,2);
    g.fillRect(10,18,2,1); g.fillRect(11,19,2,2);
    g.fillStyle=skinDk;
    g.fillRect(3,21,2,1); g.fillRect(11,21,2,1);
  });
  const shuffleB=makeTex(16,22,(g)=>{   // feet closing together
    g.clearRect(0,0,16,22);
    shuffleTop(g);
    g.fillStyle=skin;
    g.fillRect(5,18,2,3); g.fillRect(9,18,2,3);
    g.fillStyle=skinDk;
    g.fillRect(5,21,2,1); g.fillRect(9,21,2,1);
  });
  // --- backpedal, still facing the net: upright, arms out for balance,
  // short steps with the heel of the back foot lifted ---
  const backTop=(g)=>{
    headAt(g,5,1);
    g.fillStyle=kit;   g.fillRect(4,9,8,6);
    g.fillStyle=accent;g.fillRect(4,11,8,1);
    g.fillStyle=skin;
    g.fillRect(3,9,1,3); g.fillRect(12,9,1,3);
    g.fillRect(2,12,1,1); g.fillRect(13,12,1,1);   // hands out for balance
    g.fillStyle=shorts;g.fillRect(5,15,6,3);
  };
  const backA=makeTex(16,22,(g)=>{
    g.clearRect(0,0,16,22);
    backTop(g);
    g.fillStyle=skin;
    g.fillRect(6,18,1,3); g.fillRect(9,18,1,2);
    g.fillStyle=skinDk;
    g.fillRect(6,21,1,1);                          // left foot flat
    g.fillRect(9,20,1,1);                          // right heel up, stepping back
  });
  const backB=makeTex(16,22,(g)=>{
    g.clearRect(0,0,16,22);
    backTop(g);
    g.fillStyle=skin;
    g.fillRect(9,18,1,3); g.fillRect(6,18,1,2);
    g.fillStyle=skinDk;
    g.fillRect(9,21,1,1);                          // right foot flat
    g.fillRect(6,20,1,1);                          // left heel up, stepping back
  });
  return {idle,sideA,sideB,dig,
          shuffleA,shuffleB,backA,backB,diveLaunch,diveFly,diveSlide,
          bodies,skin,
          turned:{ready:readyD,bump:bumpD}};
}

// national kits: USA white/red trim/blue shorts, SWE yellow/blue.
// USA play the near court facing the net, so we see their backs (no eyes);
// Sweden face the camera. Profiles are shared, one eye on the leading side.
// [kit, accent, shorts, skin, hair, back]
const KITS = {
  'USA-1': ['#f2f2f8','#e03d3d','#2440b0','#c98850','#3a2a1a',true],
  'USA-2': ['#f2f2f8','#e03d3d','#2440b0','#8a5a33','#181818',true],
  'SWE-1': ['#ffd21f','#2f6fd6','#2f6fd6','#e8b98a','#e8d24d',false],
  'SWE-2': ['#ffd21f','#2f6fd6','#2f6fd6','#e8b98a','#b06a2a',false],
};

// pose & animation selection — head-up front view; lateral runs
// switch to the side profile (mirrored when heading left);
// backward movement runs on the front frames for now
// torso: straight or diagonal, from the aim cursor (while planted) or from
// where the last touch was sent (during the contact pose). The angle is
// measured against the player's "forward" (toward the net); hysteresis keeps
// the pose from flickering when the cursor sits on the threshold.
// dive: height of the flight arc, and the last share of the time on the sand
// spent getting back up (crouched, upright)
const DIVE_LIFT=0.6, GETUP_SHARE=0.35;
const TURN_ON=25*Math.PI/180, TURN_OFF=18*Math.PI/180;
function bodyTurn(p, v){
  let tx=null, tz=null;
  if(p.jumpSet&&p.jumpSetAim){ tx=p.jumpSetAim.x; tz=p.jumpSetAim.z; }
  else if(p.aim){ tx=p.aim.x; tz=p.aim.z; }
  else if(p.windup>0&&p.wAim){ tx=p.wAim.x; tz=p.wAim.z; }
  else if(p.poseT>0&&p.turnX!==null){ tx=p.turnX; tz=p.turnZ; }
  if(tx===null){ v.turn=0; return 0; }
  const lateral=tx-p.x, along=(tz-p.z)*-p.side;   // forward = toward the net
  const angle=Math.atan2(Math.abs(lateral), along);
  const limit=v.turn?TURN_OFF:TURN_ON;
  v.turn=angle>limit?Math.sign(lateral)||1:0;
  return v.turn;
}

// ============================================================
// ARM RIG — left and right arm as two segments each (shoulder → elbow →
// hand), drawn pixel by pixel over an armless body. Every arm glides toward
// its own key position, so the two arms move independently and through all
// the positions in between.
//
// Key positions are written for an arm on the LEFT of the picture, in
// texture pixels: shoulder, elbow, hand. The other arm is mirrored.
// The rig picture is RIG_W = 24 pixels wide: the 16-pixel body sits in the
// middle with RIG_PAD = 4 spare pixels on each side for wide arm swings, so
// an arm's x may run from −4 (far out) to 19. It is also RIG_TOP = 4 pixels
// taller, above the head, for arms stretched up: y may run from −4 to 21.
//   z   +1 the arm is on the chest side, −1 behind the back, 0 beside the
//       body (decides whether the body hides it: USA are seen from behind,
//       Sweden from the front)
//   hs  hand size in pixels (2 = open hand)
// `left`/`right` are the player's own arms: the right one is the hitting arm.
// ============================================================
const RIG_W=24, RIG_PAD=4, RIG_TOP=4, RIG_H=22+RIG_TOP;
const A=(sx,sy,ex,ey,hx,hy,z=0,hs=1)=>({s:[sx,sy],e:[ex,ey],h:[hx,hy],z,hs});
const both=(body,a,speed=RIG_SPEED)=>({body,left:a,right:a,speed});
const RIG_SPEED=26;   // how fast the arms close on a key position (1/s)
/** Slower arm ease for ground touches so bagher/set read clearly. */
const TOUCH_SPEED=11;
const ARM_POSES={
  hang:    both('stand',  A(3,9,  3,11, 3,13)),          // arms down the sides
  ready:   both('crouch', A(2,10, 2,12, 4,14, 1)),       // hands apart in front of the hips
  // BUMP: platform formed low → contact at the waist → lifted to the chest
  bumpLow: both('low',    A(2,11, 2,14, 7,17, 1), TOUCH_SPEED),
  bump:    both('crouch', A(2,10, 3,13, 7,15, 1), TOUCH_SPEED),
  bumpUp:  both('tall',   A(3,9,  4,11, 7,11, 1), TOUCH_SPEED * 0.85),
  // SET: the hands rise above the head; the moment they get there the legs
  // start to load (`then`: the body shown once the arms have arrived) → as
  // the ball arrives the arms come down too and the legs sink fully, hands
  // to the forehead (contact) → legs and arms push up again, wrists open
  // (the set moves at a steady pace, `lin` pixels a second, instead of
  // snapping to each position and waiting there: one even rise of the hands
  // from the hips to the release)
  setPrep: {...both('stand',  A(3,9,  3,4,  4,-1, 0,2), TOUCH_SPEED), lin:22, then:'crouch'},
  set:     {...both('low',    A(2,11, 1,9,  4,5, 0,2), TOUCH_SPEED),  lin:18},
  setPush: {...both('tall',   A(3,9,  3,4,  3,-2, 0,2), TOUCH_SPEED * 0.9), lin:24},
  // ATTACK. The two run-up steps take both arms BACK to load the jump
  // (a little on the first step, more on the second, fully on the plant);
  // at take-off they come forward and both rise in front of the body up to
  // mid-head height. Then only the
  // hitting arm opens, like drawing a bow, straightens and hits, and whips
  // down across the body. `right` is the hitting arm here: for a left-handed
  // player the two arms are swapped (see drawRig).
  runBack: both('stepR',  A(3,9,  1,11, 0,13, -1)),      // step 1: arms swing back
  runDown: both('stepL',  A(3,9,  0,11, -2,12, -1)),     // step 2: further back, opening wide
  load:    both('load',   A(3,10, 0,11, -4,10, -1), 34), // plant: thrown far back, arms at full stretch
  swing:   both('air',    A(3,9,  2,11, 3,8, 1), 40),    // take-off: thrown forward, in front of the chest
  lift:    both('air',    A(3,9,  3,7,  4,4, 1)),        // both rise in front, hands at mid-head height
  cock:    {body:'arch', speed:RIG_SPEED,
            left: A(3,9, 3,5, 4,1),                      // guide arm stays up, pointing in at the ball
            right:A(3,9, -2,7, 1,3)},                    // hitting arm opens wide: elbow far back and high, hand behind the ear
  reach:   {body:'snap', speed:48,
            left: A(3,9, 0,11, 4,13, 1),                 // guide arm pulled down, elbow out, hand to the chest
            right:A(3,9, 2,4,  1,0, 0,2)},               // arm at full stretch, up and slightly out, open hand on the ball
  hit:     {body:'land', speed:34,
            left: A(3,9, 1,11, -2,13, -1),               // thrown back and out for balance
            right:A(3,9, 0,12, 6,15, 1)},                // elbow swings out wide, hand ends at the far hip
  // STRAIGHT BLOCK, two kinds:
  //  line  (down the line): arms straight up side by side, the two hands
  //        almost touching above the head
  //  horns (open block, against an attack from the middle of the net): the
  //        arms spread into a wide V and the head goes up between them
  blockLine:  both('air',     A(3,9, 4,3, 5,-3, 0,2)),
  blockHorns: both('stretch', A(3,8, 0,3, -2,-3, 0,3)),
};
// DIAGONAL BLOCK: both arms lean toward one side of the picture to close
// that diagonal. Written in picture coordinates (`sl`: the arm on the left
// of the picture, `sr`: the one on the right), the same for both views.
const flipA=(a)=>({s:[15-a.s[0],a.s[1]],e:[15-a.e[0],a.e[1]],h:[15-a.h[0]-(a.hs-1),a.h[1]],z:a.z,hs:a.hs});
ARM_POSES.blockR={body:'air', speed:RIG_SPEED, screen:true,
  sl:A(3,9,  4,4,  5,-3, 0,3),                           // inner arm, crossing above the head
  sr:A(12,9, 15,4, 17,-3, 0,3)};                         // outer arm, reaching far out to the side
ARM_POSES.blockL={body:'air', speed:RIG_SPEED, screen:true,
  sl:flipA(ARM_POSES.blockR.sr), sr:flipA(ARM_POSES.blockR.sl)};
// BLOCK STANCE at the net, before the jump: knees bent, open hands up beside
// the head. Square for a line block; for a diagonal one both hands are
// already shifted toward that side.
ARM_POSES.prepLine=both('crouch', A(2,10, 2,8, 3,5, 1,2));
ARM_POSES.prepR={body:'crouch', speed:RIG_SPEED, screen:true,
  sl:A(2,10,  3,8,  5,4, 1,2),                           // inner hand in front of the forehead
  sr:A(13,10, 15,8, 16,5, 1,2)};                         // outer hand out past the shoulder
ARM_POSES.prepL={body:'crouch', speed:RIG_SPEED, screen:true,
  sl:flipA(ARM_POSES.prepR.sr), sr:flipA(ARM_POSES.prepR.sl)};
// DIAGONAL SET: the same three beats as the straight set, on the body turned
// three-quarters. Drawn turned toward the RIGHT of the picture, in picture
// coordinates (`sl` near arm, `sr` far arm, which sits higher because it
// recedes); for a set to the left the whole picture is mirrored.
ARM_POSES.setPrepD={body:'turn', then:'turnCrouch', speed:TOUCH_SPEED, lin:22, screen:true,
  sl:A(3,10,  4,4,  6,-1, 0,2), sr:A(13,8, 14,3, 13,-2, 0,2)};
ARM_POSES.setD={body:'turnLow', speed:TOUCH_SPEED, lin:18, screen:true,
  sl:A(3,12,  2,10, 5,7,  1,2), sr:A(13,10, 15,8, 13,6, 1,2)};
ARM_POSES.setAirD={body:'turnAir', speed:TOUCH_SPEED, lin:18, screen:true,
  sl:A(3,10,  2,8,  5,5,  1,2), sr:A(13,8, 15,6, 13,4,  1,2)};
ARM_POSES.setPushD={body:'turn', speed:TOUCH_SPEED * 0.9, lin:24, screen:true,
  sl:A(3,10,  5,3,  8,-3, 0,2), sr:A(13,8, 15,2, 15,-4, 0,2)};
// DIAGONAL ATTACK: the run-up comes in at an angle and the whole attack is
// played on the body turned three-quarters. Same beats as the straight one,
// drawn turned toward the RIGHT of the picture in picture coordinates (`sl`
// near arm, `sr` far arm) and mirrored for a run-up to the left.
// The hitting arm can be the near or the far one (it depends on the view,
// the side of the turn and the player's hand): the last three beats exist
// in both versions, `N` (near arm hits) and `F` (far arm hits).
const D=(body,sl,sr,speed=RIG_SPEED)=>({body,speed,screen:true,sl,sr});
Object.assign(ARM_POSES,{
  runBackD: D('turnStepN', A(3,10, 1,12, 0,14, -1),  A(13,8, 15,10, 16,12, -1)),
  runDownD: D('turnStepF', A(3,10, 0,12, -2,13, -1), A(13,8, 16,10, 18,11, -1)),
  loadD:    D('turnLow',   A(3,12, 0,13, -4,12, -1), A(13,10, 16,11, 19,10, -1), 34),
  swingD:   D('turnAir',   A(3,10, 2,12, 4,9, 1),    A(13,8, 14,10, 14,7, 1), 40),
  liftD:    D('turnAir',   A(3,10, 3,8, 5,5, 1),     A(13,8, 14,6, 13,3, 1)),
  // bow: guide arm up at the ball, hitting arm opened, elbow back and high
  cockDN:   D('turnAir',   A(3,10, -1,8, 2,4),       A(13,8, 13,4, 12,0)),
  cockDF:   D('turnAir',   A(3,10, 4,5, 5,1),        A(13,8, 17,6, 15,2)),
  // contact: hitting arm at full stretch, guide arm pulled to the chest
  reachDN:  D('turnAir',   A(3,10, 3,4, 4,-2, 0,2),  A(13,8, 15,10, 11,11, 1), 48),
  reachDF:  D('turnAir',   A(3,10, 1,12, 5,13, 1),   A(13,8, 14,3, 14,-3, 0,2), 48),
  // whip: hitting arm down across the body, the other thrown back
  hitDN:    D('turnAir',   A(3,10, 0,13, 7,15, 1),   A(13,8, 15,10, 17,12, -1), 34),
  hitDF:    D('turnAir',   A(3,10, 1,12, -1,14, -1), A(13,8, 16,11, 9,14, 1), 34),
});
// a run-up this far off the straight line to the net is a diagonal one
const ATK_ON=22*Math.PI/180, ATK_OFF=15*Math.PI/180;
// RUN: the arm opposite to the planted leg comes forward, bent, hand at
// chest height; the other one goes back. The arms glide between the two.
const RUN_FWD=A(3,9, 2,11, 4,10, 1), RUN_BACK=A(3,9, 2,11, 1,13, -1);
ARM_POSES.runA={body:'stepL', speed:18, left:RUN_BACK, right:RUN_FWD};
ARM_POSES.runB={body:'stepR', speed:18, left:RUN_FWD,  right:RUN_BACK};
// Leg cadence: picture changes per metre run. A full-speed run (7.5 m/s)
// takes about 4 steps a second, each step being a contact and a flight
// picture: 8 changes a second, not the 22 of the old two-frame flicker.
const STEP={run:1.07, side:1.07, shuffle:1.07, backpedal:0.95, quick:3.3};
const CALL_PREP=(c)=>c.prep==='diag'?(c.dir>0?'prepR':'prepL'):'prepLine';
const CALL_JUMP=(c)=>c.jump==='diag'?(c.dir>0?'blockR':'blockL'):c.jump==='horns'?'blockHorns':'blockLine';
// the ball must be this far to one side of the blocker for a diagonal block;
// in front of the blocker, an attack within BLOCK_CENTER of the middle of
// the net gets the open block (horns), one nearer the sideline the line block
const BLOCK_DIAG=0.6, BLOCK_CENTER=1.4;
// share of a touch pose spent on the contact position before the
// follow-through, and the jump speeds that split lift / top / coming down
// hold the contact silhouette longer before follow-through (readable in play)
const CONTACT_SHARE={bump:0.58,set:0.55,spikeHit:0.35};
const FOLLOW={bump:'bumpUp',set:'setPush'};
const SWING_V=6.6, LIFT_V=4.2, DROP_V=-4.5;

const copyArm=(a)=>({s:[...a.s],e:[...a.e],h:[...a.h]});
function seg(g,x0,y0,x1,y1,put){
  x0=Math.round(x0);y0=Math.round(y0);x1=Math.round(x1);y1=Math.round(y1);
  const dx=Math.abs(x1-x0), dy=Math.abs(y1-y0), sx=x0<x1?1:-1, sy=y0<y1?1:-1;
  let err=dx-dy;
  for(;;){
    put(x0,y0);
    if(x0===x1&&y0===y1)break;
    const e2=2*err;
    if(e2>-dy){err-=dy;x0+=sx;}
    if(e2<dx){err+=dx;y0+=sy;}
  }
}
/**
 * Move both arms toward the key position `name` and redraw the player's
 * rig texture: arms hidden by the body, the armless body, arms in front.
 * `bodyName` replaces the body that normally goes with the arms; `away`
 * draws the player turned around (running back to the end line).
 */
function drawRig(v, name, dt, bodyName, away){
  const key=ARM_POSES[name], g=v.rig.g;
  const texs=away?v.away:v.texs, back=away?!v.back:v.back;
  if(!v.rig.on){                                   // coming from a baked frame: start from arms down
    v.rig.left=copyArm(ARM_POSES.hang.left); v.rig.right=copyArm(ARM_POSES.hang.right);
    v.rig.on=true;
  }
  const ease=1-Math.exp(-key.speed*dt);
  let arrived=true;                                // both hands have reached this position
  const arms=['left','right'].map(side=>{
    // seen from behind the player's left arm is on the left of the picture;
    // seen from the front it is on the right
    const mirror=(side==='right')===back;
    // left-handed: the hitting arm's positions go to the left arm, and vice versa
    const from=v.lefty?(side==='left'?'right':'left'):side;
    const cur=v.rig[side], to=key.screen?(mirror?flipA(key.sr):key.sl):key[from];
    // how much of the remaining way to cover this frame: a fixed share
    // (fast start, soft landing) or, with `lin`, a constant speed measured
    // on the joint that has the farthest to go
    let a=ease;
    if(key.lin){
      const far=Math.max(...['s','e','h'].map(j=>Math.hypot(to[j][0]-cur[j][0],to[j][1]-cur[j][1])));
      a=far>0?Math.min(1,key.lin*dt/far):1;
    }
    for(const j of ['s','e','h'])for(const i of [0,1])cur[j][i]+=(to[j][i]-cur[j][i])*a;
    if(Math.hypot(to.h[0]-cur.h[0],to.h[1]-cur.h[1])>0.6)arrived=false;
    // chest-side arms are hidden by the body from behind, back-side arms from the front
    const over=back?to.z<0:to.z>0;
    return {cur,to,mirror,over};
  });
  const paint=(arm)=>{
    const put=(x,y)=>g.fillRect((arm.mirror?15-x:x)+RIG_PAD,y+RIG_TOP,1,1);
    const {s,e,h}=arm.cur;
    g.fillStyle=texs.skin;
    seg(g,s[0],s[1],e[0],e[1],put);
    seg(g,e[0],e[1],h[0],h[1],put);
    const hx=Math.round(h[0]), hy=Math.round(h[1]);
    for(let i=0;i<arm.to.hs;i++)for(let j=0;j<arm.to.hs;j++)put(hx+i,hy+j);
  };
  g.clearRect(0,0,RIG_W,RIG_H);
  arms.filter(arm=>!arm.over).forEach(paint);
  g.drawImage(texs.bodies[bodyName||(arrived&&key.then)||key.body].image,RIG_PAD,RIG_TOP);
  arms.filter(arm=>arm.over).forEach(paint);
  v.rig.tex.needsUpdate=true;
  return v.rig.tex;
}

function syncSprite(p, v, ball, court, step){
  const texs=v.texs;
  let map=texs.idle, wide=1, rot=0, flip=1;
  const turn=bodyTurn(p,v);
  // a turnable pose: diagonal variant (drawn turned right, mirrored for left)
  // (`base`: the pose whose turned drawing stands in for these arms)
  let rig=null, rigBody=null, rigAway=false;
  const arms=(name,base=name)=>{
    if(turn&&ARM_POSES[name+'D']){ flip=turn; rig=name+'D'; }           // articulated, on the turned body
    else if(turn&&texs.turned[base]){ flip=turn; map=texs.turned[base]; }   // fixed three-quarter drawing
    else rig=name;
  };
  // time since the last frame: given by the caller (slow motion, pause) or measured
  const now=performance.now(), dt=step??Math.min(0.05,(now-(v.t||now))/1000);
  v.t=now;
  // how far into the current touch pose we are (0 at contact, 1 at the end)
  if(p.poseT>v.poseT)v.poseMax=p.poseT;
  v.poseT=p.poseT;
  const beat=p.poseT>0?1-p.poseT/(v.poseMax||p.poseT):0;
  // a jump is a block when it starts while the opponents have the ball on
  // their side; decided at take-off and kept until landing. With the ball
  // off to one side the block is diagonal (the arms lean that way); with the
  // ball in front it is the open block against an attack from the middle of
  // the net, the line block otherwise.
  if(!p.air)v.block=null;
  else if(v.block===null){
    const blocking=!p.blockCall&&ball&&court&&ball.live&&ball.lastSide!==p.side&&!isOnCourtSide(ball.z,p.side,court);
    const dx=blocking?ball.x-p.x:0;
    const central=blocking&&Math.abs(ball.x-court.centerX)<BLOCK_CENTER;
    // a called block jumps what was called, whatever the ball does
    v.block=p.blockCall?CALL_JUMP(p.blockCall)
      :!blocking?false:dx>BLOCK_DIAG?'blockR':dx<-BLOCK_DIAG?'blockL':central?'blockHorns':'blockLine';
  }
  const runUp=approachPhase(p);
  // diagonal attack: the side the run-up leans to, kept through the jump
  // and the swing, dropped once the player is back on the sand
  if(p.approach){
    const lat=p.approach.dirX, fwd=-p.approach.dirZ*p.side;
    const ang=Math.atan2(Math.abs(lat),fwd);
    v.atk=ang>(v.atk?ATK_OFF:ATK_ON)?Math.sign(lat)||1:0;
  }else if(!p.air&&!(p.poseT>0&&p.poseKind==='spikeHit')) v.atk=0;
  // on the turned body, which of the two drawn arms is the hitting one
  const farHits=((v.back!==(v.atk<0))!==(p.hand==='left'));
  const atkD=(name,sided)=>{ rig=name+'D'+(sided?(farHits?'F':'N'):''); flip=v.atk; };
  let tall=1, lift=0;
  if(p.diveT>0||(p.downT>0&&p.downT>DOWN_TIME*GETUP_SHARE)){
    // dive: launch, stretched flight, then the slide on the sand; the sprite
    // is turned so its head leads along the dive
    tall=28/22;
    rot=Math.atan2(-p.diveDx,-(p.diveDz||0));
    if(p.diveT>0){
      const k=1-p.diveT/DIVE_TIME;                  // 0 at take-off → 1 at landing
      map=k<0.22?texs.diveLaunch:texs.diveFly;
      lift=Math.sin(Math.PI*k)*DIVE_LIFT;           // low arc over the sand
    }else map=texs.diveSlide;
  }else if(p.downT>0){
    rig='ready';                                    // getting back up: crouched, on the feet
  }else if(p.blockCall&&!p.air){
    // block called: stance at the net with the hands up; moving sideways,
    // quick side steps under the same hands
    rig=CALL_PREP(p.blockCall);
    if(Math.hypot(p.vx,p.vz)>1.4) rigBody=Math.floor(p.stride*STEP.quick)%2?'sideB':'sideA';
  }else if(runUp){
    // attack run-up: LEFT step, RIGHT step, then the left closes into the load
    // the arms load the jump: back, further back, fully back on the plant
    const beatName=runUp==='step1'?'runBack':runUp==='step2'?'runDown':'load';
    if(v.atk)atkD(beatName); else rig=beatName;
  }else if(p.serve&&p.serve.phase!=='done'){
    // SERVE: toss (hand up) → cock / charge → spikeHit follow-through.
    // Jump floats/spins reuse the airborne attack arm cycle once off the sand.
    const sp=p.serve.phase;
    if(p.poseT>0&&p.poseKind==='spikeHit'){
      const late=beat>=(CONTACT_SHARE.spikeHit??1);
      if(p.air){ if(late)rig='hit'; else rig='reach'; }
      else{ if(late)rig='hit'; else rig='reach'; }
    }else if(p.air){
      if(p.jumpV>SWING_V)rig='swing';
      else if(p.jumpV>LIFT_V)rig='lift';
      else if(sp==='charge'||sp==='ready')rig='cock';
      else rig='lift';
    }else if(sp==='toss'){
      arms('setPrep','set');                          // tossing hand up
    }else if(sp==='ready'||sp==='charge'){
      rig='cock';                                     // arm loaded, waiting to hit
    }else{
      arms('ready');
    }
  }else if(p.jumpSet){
    // JUMP SET: a jump on the spot with the arms of the standing set. The
    // legs load on the sand while the hands rise; in the air the hands are
    // above the head, come down to the forehead as the ball arrives, push
    // up again, and drop for the landing. Aimed off to one side (`turn`),
    // the same on the body turned three-quarters, mirrored for the left.
    const D=turn?'D':'', inAir=turn?'turnAir':'air', contact=turn?'setAirD':'set';
    if(turn)flip=turn;
    if(!p.air){ rig='setPrep'+D; rigBody=turn?'turnCrouch':'crouch'; }
    else if(p.poseT>0&&p.poseKind==='set'){
      const late=beat>=CONTACT_SHARE.set;
      rig=late?'setPush'+D:contact; rigBody=late&&!turn?'stretch':inAir;
    }
    else if(p.windup>0){ rig=contact; rigBody=inAir; }
    else if(p.jumpSet==='done'){ rig='hang'; rigBody=inAir; }
    else{ rig='setPrep'+D; rigBody=inAir; }
  }else if(p.poseT>0){
    const k=p.poseKind, late=beat>=(CONTACT_SHARE[k]??1);
    if(k==='spikeHit'){                                          // full reach, then the whip down
      if(v.atk)atkD(late?'hit':'reach',true); else rig=late?'hit':'reach';
    }
    else if(k==='dig'){ map=texs.dig; wide=1.25; if(turn)flip=turn; }   // the dig already leans; mirror it to the turn side
    else if(late&&FOLLOW[k]) arms(FOLLOW[k],k);                  // lift the platform / push the set out
    else if(ARM_POSES[k]) arms(k);
  }else if(p.windup>0||p.ready||p.aim){
    // planted: the arms already shape the touch the button asked for
    const mode=p.aim?p.aim.mode:(p.windup>0&&p.wKind==='human'?p.wMode:null);
    if(mode==='bump')arms('bumpLow','bump'); else if(mode==='set')arms(p.windup>0?'set':'setPrep','set');   // the descent starts as the ball arrives else arms('ready');
  }else if(p.air){
    // both arms swing up off the sand; at the top a block locks them over
    // the net, an attack draws the bow; a block lowers them coming down
    if(v.atk&&!v.block){                            // diagonal attack, on the turned body
      if(p.jumpV>SWING_V)atkD('swing'); else if(p.jumpV>LIFT_V)atkD('lift'); else atkD('cock',true);
    }
    else if(p.jumpV>SWING_V) rig='swing';           // arms thrown forward first...
    else if(p.jumpV>LIFT_V) rig='lift';             // ...then up
    else if(v.block) rig=p.jumpV<DROP_V?'lift':v.block;
    else rig='cock';
  }else{
    const spd=Math.hypot(p.vx,p.vz);
    if(spd>1.4&&!p.air){
      // footwork picked by the logic (js/logic/players.js gaitVelocity)
      const step=(rate)=>Math.floor(p.stride*rate)%2;
      switch(p.gait){
        case 'shuffle':                                     // side steps, facing the net
          map=step(STEP.shuffle)?texs.shuffleB:texs.shuffleA; break;
        case 'backpedal':                                   // short steps back, facing the net
          map=step(STEP.backpedal)?texs.backB:texs.backA; break;
        case 'sideRun':                                     // profile run
          map=step(STEP.side)?texs.sideB:texs.sideA; flip=p.vx<0?-1:1; break;
        default: {
          // run toward the net, or turned around toward the end line:
          // left step, flight, right step, flight — the arms already
          // swinging toward the next step during each flight
          const beat4=Math.floor(p.stride*STEP.run)%4;
          rig=beat4===0||beat4===3?'runA':'runB';
          if(beat4%2)rigBody='air';
          rigAway=p.gait==='backRun';
        }
      }
    }
  }
  v.lefty=p.hand==='left';
  let up=0;
  if(rig){ map=drawRig(v,rig,dt,rigBody,rigAway); wide=RIG_W/16; tall=RIG_H/22; up=RIG_TOP/2/22*1.35; }   // bigger picture, same pixel size, feet in the same place
  else v.rig.on=false;
  if(v.mesh.material.map!==map){v.mesh.material.map=map;}
  v.mesh.rotation.z=rot;
  // ease the dive height so a touch in mid-flight does not snap to the sand
  v.lift+=(lift-v.lift)*0.35;
  const h=p.jumpH+v.lift;
  const sc=1+h*0.22;
  v.mesh.scale.set(sc*wide*flip,sc*tall,1);
  v.mesh.position.set(p.x,0.1,p.z-h*0.10-up*sc);
  const shs=Math.max(0.5,1-h*0.28);
  v.shadow.scale.set(shs,shs,1);
  v.shadow.position.set(p.x,0.04,p.z+0.35);
}

/**
 * Sprites and shadows for the players, matched by name to their kit.
 * @param {THREE.Scene} scene
 * @param {object[]} players states from js/logic/players.js
 */
export function createPlayersView(scene, players){
  const views=players.map(p=>{
    const kit=KITS[p.name];
    const texs=playerTexSet(...kit);
    // running to the end line the player has turned around: the same
    // drawings from the other side (USA show their face, Sweden their back)
    const away=playerTexSet(...kit.slice(0,5),!kit[5]);
    const mesh=flatPlane(1.0,1.35,texs.idle);
    mesh.position.set(p.x,0.1,p.z);scene.add(mesh);
    const shadow=flatPlane(1.0,0.5,getShadowTex());
    shadow.position.set(p.x,0.04,p.z+0.35);scene.add(shadow);
    // the arm rig paints into its own small canvas, one per player
    const canvas=document.createElement('canvas'); canvas.width=RIG_W; canvas.height=RIG_H;
    const tex=new THREE.CanvasTexture(canvas);
    tex.magFilter=THREE.NearestFilter; tex.minFilter=THREE.NearestFilter;
    const rig={g:canvas.getContext('2d'),tex,on:false,left:null,right:null};
    return {mesh,shadow,texs,away,back:kit[5],rig,atk:0,turn:0,lift:0,poseT:0,poseMax:0,block:null,t:0};
  });
  return {
    /**
     * Push every player's simulation state onto its sprite and shadow.
     * `ball` and `court` tell a block from an attack jump (optional).
     * `dt`: seconds since the last call, when the caller runs its own clock.
     */
    sync(ball, court, dt){ players.forEach((p,i)=>syncSprite(p,views[i],ball,court,dt)); },
  };
}
