# Vehicles and transit — future driving and metro systems (design note)

**Status: FUTURE. Nothing here is built.** El asked for this (gameplay pass 2) as a note for later: driving and,
if needed, metro riding with the feel of a big first-person open-city RPG (El named Cyberpunk 2077 as the
reference for the *feel*).

**Gate: El's approval of a scope change.**
- The brief rules vehicle driving out for v0.1, in §01: "No sprawling open world, multiplayer, vehicle driving…".
- Driving only makes sense in a much larger world than one 82 m street. That is scaling content, and the brief
  says "Owner approval is required before scaling content or changing the engine."
- So this note is a plan to approve or reject. It is not work in progress.

**Order:** after v0.2 (visual uplift) and after the engine decision gate (`docs/PLAN.md`). Vehicle physics, world
streaming and traffic AI are where Godot and Unreal differ most, so the engine choice comes first.

**Reference rule:** the reference game is used for genre conventions only. That means first-person cockpit
driving, a third-person chase camera, a calm city ride, and skipping a ride with a fade. Nothing is copied from
it: no vehicle designs, makes or names; no UI, HUD or map style; no radio stations, music or voices; no districts,
maps, logos or dialogue. All vehicles, operators, lines and stations are original.

---

## 1. What it should feel like (experience goals)

Each goal has a plain test El can do with a controller in hand.

| # | Goal | What it means in play | How El would judge it |
| --- | --- | --- | --- |
| 1 | **Weight** | Cars lean into corners, dip under braking, squat when accelerating. Bigger vehicles feel heavier and slower to turn. | Brake hard from speed: the nose dips and the car settles. A van never turns like a bike. |
| 2 | **Readable grip** | You feel the tyres let go before you spin. A handbrake turn or a lift-off slide is controllable. | Push into a corner too fast: the car slides progressively, not suddenly. |
| 3 | **Two good cameras** | First-person cockpit (the default for an immersive sim), plus a third-person chase camera. Switch at any time. | Cockpit: the dashboard, wheel and mirrors read well and the head turns with the mouse. Chase: no clipping or jitter. |
| 4 | **Seamless** | Walk up, open the door, get in, drive, stop, get out. No loading screen and no teleport. | Enter and exit five times in a row, in the street and in a garage. |
| 5 | **The city from the road** | The street keeps its density at speed. Traffic, pedestrians and lights carry on around you. | Drive a loop at speed with no visible pop-in near the road and no hitches. |
| 6 | **Sound sells speed** | The engine changes with RPM and load. Tyres, wind, rain on the roof and passing traffic are all audible. Original in-car music is optional. | With your eyes closed you can hear accelerating, braking, sliding and speed. |
| 7 | **Metro: a calm ride** | Walk into a station, pass the gate, wait on the platform, board, sit or stand, watch the city slide by, get off. Or skip the ride. | Ride one stop in real time with nothing breaking. Then skip one and arrive at the right place and time. |
| 8 | **Fits NOEN's rules** | Nobody dies (brief), no firearms, no real brands. Vehicle "hacks" use the existing cyberdeck and fictional networks. | Hitting a pedestrian is prevented or harmless. No vehicle carries a gun. |

---

## 2. Driving: the parts and how each works

### 2.1 Player flow
1. **Get a vehicle.** Your own car comes from a garage or is called to you. A called car drives itself to the
   nearest road point using the traffic road graph (2.5). Stealing cars is a design question for El (see 7).
2. **Enter.** Walk to the door and press interact. A short animation plays (door, sit, seat belt). The camera
   blends into the cockpit. The car becomes the thing you control and the on-foot player is parked inside it.
3. **Drive.** Throttle, brake and steer, plus handbrake, horn, lights, camera switch and radio. A gamepad gives
   analogue control. Keyboard input is smoothed so the car does not twitch.
4. **Exit.** Press interact when slow or stopped. The exit side is picked by checking for free space. An unsafe
   exit at speed is not allowed, which keeps it non-lethal.
5. **Leave it.** A parked car stays where you left it until it is far away and out of sight. A called car can
   be sent back.

### 2.2 Handling model (the "feel")
Use a **custom raycast vehicle**: one rigid body for the chassis, plus four ray or shape casts as wheels. Most
open-world games use this approach.
- **Suspension:** each wheel is a spring with a damper, which gives body roll, dive and squat for free.
  - Tune per vehicle: rest length, stiffness, damping, and anti-roll bars.
- **Tyres:** grip follows a slip curve. Grip rises with slip up to a peak, then falls off, separately sideways
  and forwards.
  - Use a simplified "magic formula" style curve: 3–4 numbers per tyre in a data file.
  - Load on each wheel scales its grip. That makes weight transfer matter: braking adds front grip, lifting off
    mid-corner makes the rear light.
- **Drivetrain:** a torque curve over RPM, gears with automatic shifting (manual optional), and a differential.
  FWD, RWD or AWD is set per vehicle.
- **Assists (switchable):** ABS, traction control, stability control, speed-sensitive steering and a drift
  assist. Defaults are generous on keyboard and lighter on a gamepad.
- **Aero:** drag and a little downforce, so top speed is a balance and not a hard cap.
- **Data-driven:** every number lives in `data/vehicles/<id>.json`, the same pattern as the mobility tree. Tuning
  then never needs code.

Why custom rather than a built-in vehicle node:
- Godot's `VehicleBody3D` is basic: it has no tyre curve and no weight-transfer grip. Its support under the Jolt
  physics backend this project uses has to be checked for the pinned version (NOT VERIFIED here).
- Unreal's Chaos Vehicles are far more complete and would be the starting point there.

**Vehicle classes** (original designs, few and distinct):
- compact city car
- utility van
- motorbike, which needs a lean model and is a later phase
- heavy service vehicle, slow and mostly for traffic

### 2.3 Cameras
- **Cockpit (default):**
  - Head look with the mouse, clamped.
  - A small lean into corners and slight shake from the road surface.
  - FOV opens a few degrees with speed.
  - Mirrors are a cost question: render-to-texture mirrors cost a full extra view each. Start with one rear-view
    mirror at low resolution and low update rate.
- **Chase:**
  - A spring-arm camera behind and above, with lag on rotation and position.
  - It looks ahead into turns and pulls back with speed.
  - A collision probe stops it going through walls.
- **Comfort options:** camera shake off, FOV kick off, and horizon lock for motion-sensitive players.

### 2.4 Audio
- **Engine:** two to four looping recordings, or generated loops (the project synthesises audio offline today),
  crossfaded by RPM and throttle load. Add an exhaust layer, a turbo or electric whine per class, and a gear-change
  blip.
- **Other sounds:** tyre scrub and squeal from slip, wind rising with speed, suspension thumps, rain on the roof
  (the street already has rain), interior muffling with the doors shut, and impacts by force.
- **Traffic:** passing vehicles with Doppler shift, and horns used sparingly.
- **Radio (optional):** original music only, with invented station identities and no real stations. Music must
  not bury the ambience (brief).

### 2.5 Traffic
- **Road graph:** roads are splines carrying lane data: lane count, direction, speed limit, and links at
  junctions. Signals run phase timers. One source builds both the road mesh and the traffic graph, so they
  cannot disagree.
- **Driving AI:** each traffic car follows a lane path.
  - Speed comes from the **Intelligent Driver Model**: a short formula that keeps a safe gap behind the car ahead
    and brakes smoothly.
  - Lane changes happen only with a gap. Cars stop at red signals and yield at junctions.
  - Cars react to the player: they brake, honk, and steer around a stopped car.
- **Population:** cars spawn and despawn out of sight in a ring around the player. Density is set by district
  and time of day. Parked cars are cheap static props until disturbed.
- **Budget:** far traffic runs at a low update rate, the same "limited cadence" rule the brief sets for NPCs.
  Only nearby cars get full physics.

### 2.6 Pedestrians around vehicles (non-lethal by design)
- Pedestrians use pavements and crossings, and wait for signals.
- At speed, a nearby pedestrian dodges clear early. The car also gets a soft brake assist toward people inside a
  short cone.
- If contact still happens, it is a non-lethal knockdown: the person falls, gets up, and is angry or scared.
  Witnesses and security react, which feeds the existing alarm and heat systems. Nobody dies.
- Cars are never weapons: there are no run-over rewards and no vehicle-mounted guns.

### 2.7 Damage and failure
- Visual damage: swapped panels or dents, scratches and dirt decals, cracked glass, lights out, smoke when badly
  damaged.
- A heavily damaged car **stalls and disables**. It does not explode.
- Repair happens at a garage, or by calling a replacement.

### 2.8 Cyberdeck tie-in (needs lore sign-off)
Vehicles have fictional onboard systems, so the cyberdeck and DAEMON design can extend to them. All of these are
fictional simulations, as the brief requires.
- **Examples:** stall the engine, sound the horn to distract, unlock the doors, flash the lights, or kill the
  headlights to hide in the dark.
- **Same rules as today:** buffer cost, upload time while aiming, IC modifiers, and trace-back.
- **Canon question for El:** whether vehicles run on WaveOS-style systems. Until El rules on it, this is
  INVENTED_TEST.

### 2.9 Navigation and HUD
- **GPS:** A* over the road graph, drawn as a path on the minimap and as subtle arrows on the road. The design is
  original and is not the reference game's style.
- **Cockpit:** speed and gear on the in-world dashboard (diegetic first), plus a minimal HUD fallback.

---

## 3. Metro riding: the parts and how each works

**Canon note:** "High-city rail" is CANON (lore index) and is already on screen as a distant elevated silhouette
with ambience. A rideable metro could be that rail. Who may ride it, and whether it stops near the Wastes, are
canon questions for El. Until then, any operator, line or station name is INVENTED_TEST.

### 3.1 Player flow
1. **Station:** walk in from the street, with no loading screen. Pass a fare gate that charges credits, or use a
   pass. A departures board shows the next trains, driven by the timetable.
2. **Platform:** wait in real time, with announcements and the train arriving. Original voice lines or chimes are
   made offline, with no runtime AI or network (brief).
3. **Board:** doors open on a timer. Walk in, then sit (interact with a seat) or stand.
4. **Ride:** the train moves along the elevated track with the city passing. Ambient passengers ride too. You
   can walk around the carriage.
5. **Arrive or skip:** get off at any stop. Or choose **skip**: a short fade, the clock advances by the ride
   time, and you are on the destination platform. Stations double as fast-travel points.

### 3.2 How it is built
- **Track:** splines with station markers. The data lives in `data/transit/lines.json`: stations, distances,
  dwell times, headway and service hours.
- **Train:** a kinematic body moved along the spline by the timetable. It is not physics-driven, so it is exact
  and repeatable. Doors are animated. The carriage interior is a small scene.
- **Riding inside a moving train (the tricky part):** the player must move with the carriage.
  - Godot's `CharacterBody3D` already inherits a moving floor's velocity. The train must report that velocity,
    which `AnimatableBody3D` does when moved in physics.
  - Long rides at speed need care with jitter. Physics interpolation is already on in this project.
  - A test route rides end to end and checks the player never slides, falls through or is left behind.
- **The world outside:** it streams in ahead of the train and out behind it. From an elevated track, distant
  blocks are impostors (flat cards or low-detail shells). Only the near band is full detail.
- **Skip ride:** skipping is a teleport plus a time advance. It must keep the mission state, the clock and the
  save all consistent. That fits the existing `WorldState` and save model.

### 3.3 What makes it feel good
- The camera sways gently with track curvature and joints.
- Light changes as you pass between buildings: shadows sweep through the carriage.
- Rain streaks the windows when the rain preset is on.
- Announcements and chimes come at the right moments.
- A view worth looking at: the skyline, the high city, and the street level below.

---

## 4. What the world needs before any of this works

This is the real cost. **Vela Street is one 82 m street. Driving needs kilometres of road.**

| Need | Why | What it involves |
| --- | --- | --- |
| **World streaming** | A city does not fit in memory at once | The city is cut into chunks loaded in the background as you approach (Godot: threaded resource loading; Unreal: World Partition). No hitch when a chunk loads |
| **Large-coordinate precision** | Single-precision floats jitter far from the origin (noticeable beyond a few km) | Either shift the world origin as the player moves, or build Godot with double precision. Decide early, because it affects everything |
| **LOD / HLOD / impostors** | Thousands of buildings in view at speed | Several detail levels per building, merged far blocks, and impostor cards for the skyline |
| **Occlusion culling** | Streets hide most of the city | Baked occluders per chunk |
| **Road-building tool** | Roads must be authored fast and stay consistent | One spline tool that outputs road and pavement meshes, kerbs, markings (decals), lane-graph data and colliders. Built in Blender scripts or in the engine |
| **Navigation per chunk** | Pedestrians and guards still need paths | Navmesh baked per chunk and stitched at the edges |
| **Content volume** | Roads alone are empty | Districts, intersections, car parks, shops, signage and dressing. This is the biggest cost, and it scales with art headcount |
| **Save and state at city scale** | Parked cars and changed world state must persist | Extend the save to chunked world state |

---

## 5. Engine notes (feeds the engine decision gate)

| Area | Godot 4 (current) | Unreal Engine 5 |
| --- | --- | --- |
| Vehicle physics | Custom raycast vehicle on a rigid body (recommended). Built-in `VehicleBody3D` is basic, and its Jolt support is unverified | Chaos Vehicles: mature, with tyre and suspension models out of the box |
| World streaming | Must be built: chunk manager, threaded loading, origin shifting | World Partition, with streaming and HLOD built in |
| Traffic and crowds | Must be built: lane graph, IDM drivers, pooling | Mass Entity, with the City Sample's traffic and crowd approach as reference (check licence terms per asset) |
| Far detail | Mesh LOD, visibility ranges, occluders | Nanite geometry and HLOD |
| Effort to reach "big city with driving" | Much more engineering by us | Much more of it exists already; content cost is similar on both |

**Recommendation:** if El wants driving as a core feature, weigh it heavily at the engine gate. On Godot it
roughly doubles the engineering before the first good drive.

---

## 6. Phased steps, with "done when" for each

Every phase keeps the project's evidence rules. Each feature gets headless route tests like `parkour` and
`edges`. Feel is judged by El on a GPU PC. Numbers are measured, never claimed.

| Phase | Scope | Done when |
| --- | --- | --- |
| **D0 — Handling prototype** | One original compact car on a test track built in code, like the parkour course. Raycast suspension, tyre curve, assists, both cameras, enter/exit, engine audio | Route `drive_handling` measures 0–100 km/h time, 100–0 braking distance, turning circle and slalom stability against the tuning targets in data. El drives it and signs off the feel |
| **D1 — One road loop** | A block-sized loop around an extended Vela Street (needs new street content, so El approval), a road graph, signals, parked cars, pedestrians that avoid traffic, GPS | Route `drive_loop` drives the loop with traffic and no collisions or stalls. No hitch over the frame budget on El's GPU PC (measured) |
| **D2 — District** | Streaming chunks, traffic density by area, summon from a garage, damage and stall, vehicle DAEMONs (if lore-approved) | A 10-minute benchmark drive with a recorded frame-time CSV meets the 60 FPS gate on the target PC. Save and load keep parked cars |
| **D3 — More classes** | Van, then motorbike (lean model), then heavy traffic vehicles | Per-class handling routes pass. El signs off each class |
| **M0 — Metro prototype** | One train on a two-station loop, riding with moving-floor physics, doors, timetable, skip ride | Route `metro_ride` rides end to end with no slide or fall-through, and arrives within ±1 s of the timetable. The skip arrives with clock and mission state intact |
| **M1 — A line** | Several stations, departures boards, announcements, fast travel, ambient riders | El rides a full line. A benchmark ride meets the frame budget with streaming active |

**Tuning targets to start from** (to be tuned, not measured; these describe the feel, not real cars):

| Vehicle | 0–100 km/h | Top speed | 100–0 braking | Character |
| --- | --- | --- | --- | --- |
| Compact | ≈ 9 s | ≈ 170 km/h | ≈ 40 m | Nimble, forgiving |
| Utility van | ≈ 14 s | ≈ 140 km/h | ≈ 48 m | Heavy, rolls, safe |
| Motorbike (later) | ≈ 5 s | ≈ 200 km/h | ≈ 38 m | Fast, twitchy, needs lean |

**Metro targets:**
- headway ≈ 4–6 min
- dwell ≈ 20–30 s
- station to station ≈ 60–120 s in real time, or skipped in ≈ 2 s

---

## 7. Assets and people this needs

**Assets.** All original; licences go in `assets_manifest.json`.

| Item | Detail |
| --- | --- |
| Cars | An exterior plus a full interior for the cockpit view |
| Car geometry | About 50–100k triangles for the player car at LOD0, plus 3–4 LODs. Traffic versions are lighter |
| Car parts | Separate wheels, doors and steering wheel. Glass, emissive lights and damage variants |
| Train | Carriage exterior and interior, doors and seats |
| Station kit | Stations, gates, boards and signage, all original |
| Road kit | Asphalt and markings (decals), kerbs, signals, street furniture and road signs |
| Audio | Engine loop sets per class, tyres, wind, interior ambience, train sounds and announcements, all made offline |

**People** (in addition to the v0.2 needs in `docs/graphics_uplift.md`):
- a **vehicle artist** (exterior and interior modelling is specialist work)
- a **technical designer** for handling tuning, with El
- **audio work** for engines

Claude can write the vehicle, traffic, streaming and transit code. Claude can also write the data, build the test
routes, create road and track geometry with scripts, and produce measurements. Claude cannot judge feel without a
person driving it, and cannot hand-model a car.

**Hardware:** El's GPU PC (driving feel and streaming can only be judged there) and a gamepad.

---

## 8. Decisions for El (before any of this starts)

1. **Approve the scope change:** driving and a larger world. The brief rules it out for v0.1.
2. **Engine:** decide at the end of v0.2. Driving weighs toward Unreal (section 5).
3. **World size for the first drivable area:** a block loop (D1), or a district (D2).
4. **Canon:**
   - Is the metro the High-city rail?
   - Who rides it, and does it serve the Wastes?
   - Do vehicles run on WaveOS-style systems that the cyberdeck can reach?
   - Can the player take cars that are not theirs?
5. **Non-lethal handling of vehicle contact:** confirm the knockdown model (section 2.6).
6. **First-person only, or also a chase camera?** The note assumes both, with first person as the default.
