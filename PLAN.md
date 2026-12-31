# TARMAC PANIC — Build Plan

> **4–6 player co-op "friendslop" airport ground-crew game.**
> Engine: **Godot 4.x** · Code: **GDScript** (all gameplay, UI, physics, networking, audio) · **GLSL** for custom shaders only.
> Feel targets: *R.E.P.O.* (tool-run chaos), *Meltdown Crew* (asymmetric roles + repair runs), *RV There Yet?* (heavy-momentum tug driving with cab-locked cameras).

---

## 1. Overview & Non-Goals

### 1.1 One-Line Pitch

4–6 friends run **2–3 assigned hangars** at a living airport: one player sits in **Control Tower** with all the manifest data and a panicked megaphone; everyone else is on the **tarmac** with zero information, a towbar, a fuel hose, and a hammer — trying to tow arriving planes in, fuel them, fix what they broke, and push them back out before the **Delay/Shutdown Meter** hits 100% and the shift ends.

### 1.2 Core Loop (locked)

1. **Inbound** — AI traffic arrives; a plane taxis toward the painted yellow/dashed apron boundary and stops.
2. **Shutdown** — plane shuts down; Control Tower reads the manifest (flight strip, fuel type Avgas/Jet-A, target fuel amount, departure deadline, damage alerts) and relays it over the desk radio / PA loudspeaker / light gun.
3. **Tow-in** — Tarmac Crew couples a pushback tug (double-pivot towbar, jackknife physics) and hauls the plane to its assigned hangar spot.
4. **Service** — Fuel it (pump gauge only visible to crew), repair localized faults (bent wingtips, leaks, stalled engines, locked gear) via tool runs from the shared rack.
5. **Pushback out** — plane is pushed/towed back to the apron departure line before the timer expires.
6. **Pressure** — Missed deadlines, stalled/unfueled planes, and collisions feed the **Delay/Shutdown Meter** toward 100% → shift ends.

### 1.3 Roles (locked — *Meltdown Crew* split)

| Role | Count | Has | Does NOT have |
|---|---|---|---|
| **Control Tower** | 1 | Full manifest data (flight strips, fuel type, exact target fuel, deadlines, damage alerts, taxiway radar), desk radio, PA loudspeaker/megaphone, swivable **light gun** (green / red / flashing red) | Direct control of planes or tugs; cannot see behind the tower glass without looking |
| **Tarmac Crew** | 3–5 | Pushback tugs, fuel hoses (**only the physical pump gauge is visible**), wheel chocks, wing-walking, field repair tools from the shared rack | Any manifest UI — no flight strips, no fuel numbers, no timers |

Comms style: **plain, panicked calls — no strict aviation jargon.** "THIS ONE'S LEAKING!" not "We have a hydraulic seep on sys 2."

### 1.4 Levels (locked — same 2–3 hangar footprint)

| Difficulty | Setting | Difficulty knobs |
|---|---|---|
| **Easy** | Private airfield | Avgas-only props, slow arrival tempo, small props (Cessna-class), near-zero AI taxiway density |
| **Medium** | MDT-style regional hub | Mixed Avgas/Jet-A, medium arrival tempo, mixed prop/airliner sizes, some AI taxiway traffic |
| **Hard** | JFK-style mega-hub | Both fuel types, fast arrival tempo, large jets, dense AI taxiway traffic, tight deadlines |

### 1.5 Networking Model (locked)

- **Local-hosted listen server**: the host runs authoritative simulation, physics, and RPC state; friends join via invite/relay (ENet via Godot `MultiplayerAPI`).
- **Clean host-disconnect screen**: "HOST LOST THE TOWER" — shift stats, reconnect-to-host button, return-to-lobby button.

### 1.6 Non-Goals (explicitly out of scope)

- ❌ **No dedicated servers** in v1; listen-server + invite only.
- ❌ **No ranked/competitive mode**, no leaderboards beyond local shift stats.
- ❌ **No realistic aviation simulation** — no checklist UI, no ATPL jargon, no complex systems (no hydraulics/electrical trees). Faults are visual, local, and tool-repairable.
- ❌ **No player-created content / mod tools** in v1.
- ❌ **No mobile/console ports** in v1 (keyboard+mouse + gamepad; voice chat via PC mic).
- ❌ **No persistent multi-day airport progression** — shifts are self-contained sessions with in-session scoring.
- ❌ **No C# anywhere.** GDScript for all scripts; GLSL only for shaders (e.g., wet-apron, rain, holographic radar, heat shimmer behind jet engines).
- ❌ **No AI-controlled human crewmates** — all 4–6 slots are real players or empty.

---

## 2. Architecture & Folder Structure

### 2.1 Tech Decisions

| Concern | Decision |
|---|---|
| Language | **GDScript 2.0** for everything; **GLSL** (`ShaderMaterial`) for wet apron, jet exhaust heat shimmer, radar sweep, light-gun beam |
| Rendering | Forward+ (needed for many dynamic lights: tower lamps, jet nav lights, hangar mood lighting) |
| Physics | Godot 4 **Jolt physics** (if available in the pinned Godot 4.x build) else default Godot Physics 3D; vehicle/tug via `VehicleBody3D` + custom towbar joints |
| Networking | `MultiplayerAPI` + `MultiplayerSpawner` + `MultiplayerSynchronizer`; RPCs for actions, sync nodes for state |
| Audio | Godot audio buses with **AudioEffectCapture / Area3D listener regions**; PTT radio over ENet RPCs carrying low-bitrate Opus via Godot's voice features or a simple voice packet |
| Save/config | `Resource`-based config (`.tres`) for level difficulty tables; JSON for shift stats |

### 2.2 Folder Structure

```
res://
  project.godot
  PLAN.md
  art/
    models/            # low-poly glTF (props, tugs, aircraft families, tools)
    textures/          # atlas textures, decals (apron paint, chocks, stripes)
    materials/         # shared .tres materials (glossy/matte/wet variants)
    shaders/           # GLSL: wet_apron.gdshader, heat_shimmer.gdshader,
                       # radar_sweep.gdshader, light_gun.gdshader, puddle_reflect.gdshader
  audio/
    sfx/               # tugs, towbar clacks, fuel pumps, hammer hits, alarms, PA stingers
    voice/             # radio squelch, PTT blips, static loops
    buses/             # (none — buses defined in project.godot)
  data/
    levels/            # easy_airfield.tres, medium_hub.tres, hard_megahub.tres
    aircraft/          # prop_small.tres, prop_large.tres, jet_regional.tres, jet_mega.tres
    tools/             # hammer.tres, spare_towbar.tres, clamp.tres, jack.tres
  scenes/
    core/              # Main.tscn, Boot.tscn, Lobby.tscn, HostDisconnect.tscn, PauseMenu.tscn
    world/
      apron/           # ApronBoundary.tscn (yellow/dashed paint), TaxiwayNetwork.tscn,
                       # Hangar_2.tscn, Hangar_3.tscn
      tower/           # ControlTowerRoom.tscn, LightGunRig.tscn, RadioDesk.tscn, PALoudspeaker.tscn
      props/           # FuelPump.tscn, ToolRack.tscn, ChockStack.tscn, TowBarCrate.tscn
    actors/
      players/         # PlayerBase.tscn, TarmacCrewRig.tscn, TowerOperatorRig.tscn
      aircraft/        # PlaneBase.tscn, PlaneProp.tscn, PlaneJet.tscn (spawner-targeted)
      vehicles/        # PushbackTug.tscn, TowBar.tscn (double-pivot), Chocks.tscn
      ai/              # TaxiTraffic.tscn (background AI planes, non-interactive at first)
    gameplay/
      loop/            # ShiftDirector.tscn, DelayMeter.tscn, FlightOrderQueue.tscn
      faults/          # FaultSpots.tscn (wingtip, leak, engine, gear anchor points)
    ui/                # HUD.tscn (DelayMeter only on crew? NO — see §5), FlightStrip.tscn,
                       # TowerManifestPanel.tscn, PumpGauge3D.tscn, RadioIndicator.tscn,
                       # SquelchOverlay.tscn, ShiftResults.tscn
  scripts/
    core/              # game.gd (autoload: GameState, ShiftDirector logic),
                       # event_bus.gd (autoload signal bus), net.gd (autoload: multiplayer glue)
    gameplay/          # flight_order.gd (FlightOrder resource), plane_base.gd,
                       # tug_controller.gd, towbar.gd, fuel_hose.gd, fuel_pump.gd,
                       # repair_tool.gd, fault_spot.gd, chock.gd, light_gun.gd,
                       # pa_loudspeaker.gd, delay_meter.gd, hangar_slot.gd
    comms/             # proximity_chat.gd, radio_channel.gd (half-duplex squelch),
                       # ptt.gd (push-to-talk binding), voice_masking.gd
    ai/                # taxi_path.gd, arrival_scheduler.gd, taxi_traffic.gd
    ui/                # hud.gd, manifest_panel.gd, pump_gauge.gd, results_screen.gd
    testing/           # loopback_harness.gd, fake_player_bot.gd, stress_harness.gd
  tests/               # GUT unit tests: test_towbar_joint.gd, test_delay_meter.gd,
                       # test_radio_squelch.gd, test_flight_order.gd
```

### 2.3 Key Resource: `FlightOrder`

`data/flight_order_template.gd` — a `Resource` script shared by Control Tower UI and the authoritative spawner:

```gdscript
# scripts/gameplay/flight_order.gd
class_name FlightOrder
extends Resource

enum FuelType { AVGAS, JET_A }
enum State { INBOUND, TAXIING, WAITING_FOR_TOW, BEING_TOWED, SERVICING, PUSHING_OUT, DEPARTED, OVERDUE }

@export var flight_id: String          # "TP-417"
@export var fuel_type: FuelType        # Avgas vs Jet-A — tower-only data
@export var target_fuel_liters: float  # exact target — tower-only data
@export var airframe_class: String     # "prop_small", "jet_regional", ...
@export var assigned_hangar: int       # 1..3 — painted apron slot
@export var deadline_seconds: float    # shutdown -> pushback-out timer
@export var spawn_point: Vector3
@export var taxi_path: PackedVector3Array
@export var initial_faults: Array[Resource]  # FaultSpec list; rolled at spawn

var state: State = State.INBOUND
var fuel_loaded: float = 0.0
var faults_repaired: int = 0
```

- Authority: **host only**. Clients receive flight strips via a `MultiplayerSynchronizer`-backed custom `MultiplayerApi` struct or RPC payload containing only the tower-visible fields (which is *all* fields — crew clients simply never receive the resource; see §2.4).
- The tower UI binds directly to `FlightOrder` properties; the crew never sees them (diegetic-only information flow).

### 2.4 Authority Boundaries

| Domain | Authority | Replication approach |
|---|---|---|
| Plane state (position, gear, engine, fuel, faults) | **Host** | `MultiplayerSynchronizer` per plane; fuel/faults as replicated vars at 10–15 Hz; transform interpolation on clients |
| Tug physics | **Host simulates; driver input replicated** | Client sends steering/throttle via RPC at 20 Hz; host runs `VehicleBody3D`; clients get synced transform. Local prediction for driver's own tug only (v1.1+, see §4) |
| Towbar coupling state | **Host** | RPC `request_coupletowbar(plane, tug)` → host validates distance/angle → RPC broadcast + Synchronizer flag |
| Repair progress | **Host** | Client RPC `apply_repair_hit(tool_id, fault_id)` → host validates tool match + proximity → RPC result (tool rack items are Synchronizer-owned) |
| Fuel pump | **Host** | RPC `pump_valve(open, rate)`; host integrates liters; only host knows exact target (crew reads the 3D gauge mesh) |
| Light gun / PA | **Host** | RPC broadcast of beam color/flash state + PA one-shot; purely cosmetic, no gameplay authority |
| Delay/Shutdown Meter | **Host only** | Host computes; Synchronizer broadcasts 0–100 to all (crew + tower see it) |
| Arrival schedule | **Host** (`arrival_scheduler.gd`) | Host spawns planes via `MultiplayerSpawner` with `FlightOrder` data filtered per peer |
| Voice/radio audio | **Peer-to-peer within listen server** | Proximity: P2P voice packets; radio channel: relayed through host for squelch arbitration |

**Critical rule:** crew clients must never receive `FlightOrder` manifest fields. Filter at the RPC layer:

```gdscript
# scripts/core/net.gd (autoload)
func send_flight_order(order: FlightOrder, to_peer: int) -> void:
    if get_remote_sender_id() == HOST_ID:  # host only
        multiplayer.rpc_id(to_peer, "_rpc_receive_order", order_to_tower_dict(order))
```

### 2.5 Audio Buses (`project.godot`)

| Bus | Effect chain | Purpose |
|---|---|---|
| `Master` | — | Final output |
| `SFX` | Compressor (gentle) | World sounds, tugs, tools |
| `SFX/EngineMask` | Lowpass + volume automation driven by nearest jet distance | Ducking layer for engine-noise masking (see below) |
| `Voice/Proximity` | Per-listener spatialization (Godot `AudioStreamPlayer3D` with distance max + attenuation) | Peer voices placed in world space; hangar reverb via `AudioEffectReverb` on hangar `Area3D` listener zones |
| `Voice/Radio` | Bandpass 300–3400 Hz + bitcrush-ish lowpass + **squelch gate** | Shared half-duplex PTT channel |
| `Ambience` | — | Wind, distant apron, hangar hum |
| `UI` | — | Menus only (never diegetic) |

**Engine masking:** each jet plane owns an `Area3D` "noise bubble." `voice_masking.gd` computes each peer's masking amount from bubble overlap and pushes it to the `SFX/EngineMask` bus + scales `Voice/Proximity` bus volume, so shouting near a running jet is genuinely hard. Hangar muffling: crossing a hangar doorway `Area3D` swaps listener reverb send and applies a lowpass ramp on `Voice/Proximity`.

---

## 3. Phased Milestones & Exit Criteria

> Every milestone is **offline-playable** unless noted. Never start a phase with a broken previous phase; exit criteria are gates.

### Milestone 0 — Offline 1-Hangar Toy (Week 1–2)

**Goal:** one player, one hangar, one tug, one plane. It feels *heavy* and it's *fun to shove a plane around*.

- [ ] Godot 4.x project scaffold per §2.2 (folders, buses, autoloads `game.gd`, `event_bus.gd`)
- [ ] Stylized low-poly test apron: painted **yellow/dashed apron boundary** decal, hangar box, apron lighting preset (see §5.4)
- [ ] `PushbackTug.tscn`: `VehicleBody3D`, heavy momentum (mass 3500 kg+, low power-to-weight, big steering lag), **cab-locked first/third camera** (spring arm with collision mask, per *RV There Yet?* feel)
- [ ] `TowBar.tscn`: **double-pivot towbar** — two `HingeJoint3D`/`Generic6DOFJoint3D` pivots (tug end + nose-gear end), tuned damping so it jackknives on hard turns
- [ ] Coupling flow: drive nose gear into towbar → prompt (E) → couple → tow → uncouple
- [ ] One static `PlaneProp.tscn` on chocks; chock placement/removal gates towbar coupling
- [ ] Placeholder GLSL: **wet apron shader** (normal-mapped puddles + glossy/matte contrast) — even before rain exists
- [ ] Cab camera shake at speed; jackknife = towbar angle > ~50° triggers "JACKKNIFED" HUD-free diegetic feedback (horn squeal + towbar drop RPC-free)

**Exit criteria (M0):**
- [ ] A solo tester can couple, tow the plane across the apron without jitter, park it in the hangar spot, and uncouple — **60 seconds, no physics explosions, no tunneling**
- [ ] Jackknifing is reachable by over-driving a corner and is *funny, not fatal* (towbar snaps back on its own)
- [ ] Tug driving at 100% speed + camera on cobble… i.e., on the wet-apron shader holds **≥ 90 FPS** on a mid-range GPU (GTX 1660-class)
- [ ] All scripts GDScript; no C# in project; shader files are `.gdshader` (GLSL)

### Milestone 1 — Apron Pass/Fail & Repair Loop (Week 3–5)

**Goal:** the full single-player loop works against a timer and a meter.

- [ ] `FlightOrder` resource + `arrival_scheduler.gd`: planes spawn, taxi along `taxi_path` to the **apron boundary**, stop, engines spool down, "shutdown" state
- [ ] `ShiftDirector.tscn` + `delay_meter.gd`: deadline missed / plane unfueled-at-departure-time / collision → meter += penalty; **100% = shift over** → `ShiftResults.tscn`
- [ ] Tower proxy (keyboard-driven for solo): a `RadioDesk.tscn` with flight-strip spawner (paper strips slide out), plain-text callout button (canned panicked phrases), **light gun rig** — swivel arm, green/red/flashing-red beam (GLSL `light_gun.gdshader` volumetric cone)
- [ ] Fuel: `FuelHose.tscn` (bendy hose via skeleton or procedural line), carry-to-pump, connect to plane port → `fuel_pump.gd` integrates flow; crew sees only the **3D pump gauge** (needle + tank stripes); tower's manifest panel shows exact target
- [ ] Wrong-fuel penalty: Jet-A plane + Avgas hose → host flags fault, meter penalty
- [ ] Faults: `FaultSpot.gd` anchored to wingtips, engines, gear, fuselage leak points; random roll per flight order
- [ ] `ToolRack.tscn` (shared rack): hammer, spare towbar, clamps, jacks — pick up / carry / return; each fault type maps to the correct tool + a **multi-hit repair mini-loop** (hold LMB, hit marker, 3–5 hits, wrench-grunt SFX)
- [ ] Collision response: tug/plane/prop collisions add meter penalty + spark/decal + localized fault chance
- [ ] Hangar slots: 1 hangar in this milestone (2–3 come in M3); painted slot numbering on apron

**Exit criteria (M1):**
- [ ] Solo playthrough of a 5-flight shift: at least one plane **fails** (overdue) and the meter visibly climbs; meter at 100% ends the shift cleanly with results screen
- [ ] Every one of the 4 fault types is reproducible via a debug key (`F1`–`F4` spawn specific fault) and repairable with the correct tool; wrong tool does **nothing** (no partial credit)
- [ ] Full loop time per plane (shutdown → pushback out) achievable in 90–150 s with one bot-speed player doing everything — i.e., the loop *needs* multiple roles to be comfortable (validated in M2/M3 playtests; here just confirm it's > solo-comfortable)
- [ ] Diegetic check: **no 2D numbers anywhere on the crew side** — grep the crew HUD scene for text nodes bound to manifest data = zero
- [ ] GUT tests pass: `test_delay_meter.gd` (penalty stacking, clamp 0–100), `test_flight_order.gd` (state machine transitions)

### Milestone 2 — Listen-Server RPC Sync & Comms (Week 6–9)

**Goal:** 4 real players over a network actually play M1's loop; radio + proximity chat carry the comedy.

- [ ] `net.gd`: host listens (ENet, invite code / LAN discover), join flow, lobby with 4–6 slots, role assignment (Tower / Tarmac ×3–5)
- [ ] Authority migration: move M1 single-player logic behind the authority table in §2.4 — host simulates, clients send input RPCs
- [ ] `MultiplayerSpawner` for planes; per-peer `FlightOrder` filtering (crew peers never get manifest fields — automated test asserts this)
- [ ] Plane/tug replication: Synchronizer transforms + interpolated remote motion; tug input RPCs at 20 Hz; **no rubber-banding on tow runs** at 30 ms simulated ping
- [ ] **Proximity chat**: `proximity_chat.gd` — P2P voice, 3D spatial falloff, hangar doorway muffle/reverb, jet engine masking per §2.5
- [ ] **Half-duplex shared radio**: one PTT channel; overlapping PTT triggers **squelch/block** (first-come wins, losers hear click + get "RADIO JAMMED" light); host arbitrates via RPC
- [ ] Tower tools over network: light gun beam state syncs to all peers; PA loudspeaker one-shots audible with distance falloff from the tower room
- [ ] Host-disconnect screen: `HostDisconnect.tscn` — "HOST LOST THE TOWER", shift stats, Return to Lobby / Quit
- [ ] Debug tooling: `/net_sim` console command to inject latency/packet loss (see §6)

**Exit criteria (M2):**
- [ ] **4 players** (1 tower + 3 crew) complete 2 full shifts over internet (not LAN) with `/net_sim 60ms 1% loss` — no desync of plane positions > 0.5 m at apron, no stuck towbars after 20 coupling attempts
- [ ] Squelch test: two players PTT simultaneously → exactly one voice gets through; both see/hear the block cue; nobody's voice is silently lost without feedback
- [ ] Proximity test: crew member inside hangar vs outside → voice audibly muffled; standing next to a running jet → voice masked to unintelligible without leaning in
- [ ] Crew client packet sniff (debug overlay toggle) confirms **zero manifest fields received** on crew peers
- [ ] Kill the host process mid-shift → every client sees the clean disconnect screen within 3 s (no freeze, no crash, no orphaned audio)
- [ ] All multiplayer code is GDScript using Godot's built-in `MultiplayerAPI` (no third-party netcode plugin)

### Milestone 3 — 2–3 Hangar Scaling & Difficulty Tuning (Week 10–13)

**Goal:** the real game: 4–6 players across 2–3 hangars, three difficulty levels, tuned panic.

- [ ] Expand apron: **2–3 hangars**, painted slot numbers, hangar reverb zones per hangar, shared tool rack placement (one central rack + hangar-local sub-racks)
- [ ] `arrival_scheduler.gd` tempo tables per difficulty (§1.4): arrival interval, airframe class mix, AI taxiway density (background `TaxiTraffic.tscn` planes that *must not collide* with player planes — host-managed yielding)
- [ ] `LevelConfig.tres` (extends Resource): arrival tempo, plane size mix, AI density, deadline slack, fault probability, meter penalty multipliers — one file per difficulty
- [ ] Hard mode: mega-hub jet arrivals (longer tow runs, bigger jackknife risk), denser taxiway AI, cross-hangar tug sharing disputes (social, not coded conflict)
- [ ] Full 6-player stress pass (§6.3) + tuning knobs: meter penalty values, deadline lengths, fuel flow rate, repair hit counts
- [ ] Mood lighting presets per hangar (dawn shift / overcast / floodlit night — §5.4); weather pass (rain + wet apron shader on all surfaces, puddle decals)
- [ ] Shift results: per-flight breakdown (on-time %, fuel accuracy, faults repaired, collisions), shift grade, "Delay/Shutdown Meter" final freeze-frame shot
- [ ] Polish pass: radio squelch SFX, PA echo in hangar, tug engine restart ritual (crank + cough = comedy), jackknife recovery horn

**Exit criteria (M3):**
- [ ] **6 players** (1 tower + 5 crew) across 3 hangars complete an Easy shift with ≥ 60% planes on time and a Medium shift where the meter reaches ~100% *sometimes but not always* — i.e., Medium is genuinely tense, Easy is warmup, Hard (playtested separately) is a wipe-fest but never-feels-unfair (every failure is traceable to a player-visible cause)
- [ ] Difficulty differs by data only: switching `LevelConfig.tres` changes tempo/size/density without code edits (verified by diffing scenes between loads)
- [ ] AI taxiway traffic never blocks the player's critical path for > 15 s without a visible reason
- [ ] 6-player stress test passes §6.3 checklist at 60 ms / 1% loss with zero crashes
- [ ] Vertical slice build (Windows exe) runs 30 minutes solo-hosted with 5 joiners, memory stable (±150 MB over 30 min)

---

## 4. Networking & Physics Sync Risks

### 4.1 Risk Register

| # | Risk | Impact | Mitigation | Test |
|---|---|---|---|---|
| R1 | **Towbar joint instability** — host-simulated 6DOF joints + client interpolation = visible tug/plane separation or rubber-band snap | Core mechanic breaks; comms turn to frustration | Towbar simulates **host-only**; clients render interpolated tug + plane poses and *never* simulate the joint locally. Coupling validated host-side (distance + angle gate). Joint uses `Generic6DOFJoint3D` with angular limits + high damping; towbar max stretch clamp in host tick | `/net_sim 120ms 3% loss`, 20 tow runs, assert max separation < 0.3 m |
| R2 | **Jackknife oscillation** — light towbar + stiff joints + high tick = oscillation | Towbar vibrates/explodes on turns | Mass-ratio rule: towbar mass < 5% of plane mass; joint damping scaled by relative angular velocity; hard angular stop at ±60° with spring-back | Unit test: drive full-lock circles at max speed 60 s, assert no NaN, no joint error > limit |
| R3 | **Host authority latency** — driver input → host → synced transform feels laggy | Tug driving feels like driving through pudding | 20 Hz input RPCs + client-side *visual* steering prediction (wheel angle + engine sound immediate, body follows host). Acceptable in v1; v1.1 adds local tug prediction with host reconciliation | Blind-drive test: 3 drivers rate "responsiveness" 1–5, mean ≥ 3 at 60 ms |
| R4 | **Tick-rate mismatch / burst sync** — Synchronizer deltas flood host uplink | Lag spikes when 6 players act at once | Stagger sync intervals: planes 15 Hz, tugs 10 Hz, props event-driven; `MultiplayerSynchronizer` `replication_interval` per node; RPC coalescing for repair hits | 6-bot chaos harness (§6.3): host CPU < 60%, no 500 ms+ frame spikes |
| R5 | **Desync of plane state (fuel/faults)** — client gauge shows different fuel than host truth | Crew fuels to wrong amount; unwinnable confusion | Fuel level is a replicated var (host truth); pump gauge is a *render of replicated value*, not local integration. Fault states replicated as bitmask; repair hits are RPCs to host, never local | Fuel-to-exact-target test across 10 networked refuels: gauge error < 2% of tank |
| R6 | **Host disconnect** mid-shift | Session lost, players stuck | Clean `HostDisconnect.tscn` on `multiplayer_peer` close/error; freeze sim host-side; clients show screen within 3 s; no audio left playing | Kill -9 host process; assert screen + silence within 3 s on all clients |
| R7 | **Radio squelch races** — two PTTs arrive same tick | Both voices dropped or both heard (breaking half-duplex) | Host arbitrates: first RPC received wins the channel slot for its duration; late PTT gets reject RPC → squelch cue | Simultaneous PTT fuzz: 200 trials, assert exactly ≤ 1 channel user each time |
| R8 | **Spawner desync** — client spawns planes host didn't, or misses orders | Ghost planes, missing flights | All plane spawns via `MultiplayerSpawner` (host = spawner authority); `FlightOrder` filtering per peer enforced in `net.gd` with an automated packet-shape assertion in tests | Test: join as crew peer, assert received RPC payloads contain no manifest keys |
| R9 | **Physics tunneling** — fast tug through hangar walls / planes through each other | Planes end up inside geometry, faults unreachable | Collision layers: tug/plane/prop/structure; host-side continuous-collision checks on towed planes (swept check at high speed); indestructible world bounds | Ram-test: tug at max speed into every wall/prop 50×, assert no penetration > 0.1 m |
| R10 | **Voice packet loss over relay** | Comms unintelligible exactly when needed | Voice on separate lower-reliability channel; 20% packet-loss tolerance test; squelch cue on total voice dropout | `/net_sim 300ms 10% loss` voice call test |

### 4.2 Tick & Rate Budget (host, 6 players)

| System | Rate | Notes |
|---|---|---|
| Host physics/sim tick | 60 Hz fixed (`PhysicsServer` default) | Authoritative for everything |
| Tug driver input RPC | 20 Hz per driver | ≤ 120 RPC/s total at 6 drivers |
| Plane transform sync | 15 Hz + interpolation | Only for planes within 250 m of any peer |
| Fuel/fault bitmask sync | 5 Hz or on-change | Event-driven, cheap |
| Repair hit RPC | Event | Host validates & broadcasts result |
| Voice (proximity) | 50 packets/s per talker, Opus ~24 kbps | Via peer voice, not game RPCs |
| Radio channel arbitration | Event RPC | Host arbitrates PTT grants |
| Delay meter | 2 Hz broadcast | Cosmetic precision is enough |

### 4.3 Host Authority Rules (enforced in code review)

- [ ] **No client ever writes** to plane/tug/fault/meter state — only via RPC to host; host validates (distance, ownership, tool match) then mutates and replicates.
- [ ] `if not multiplayer.is_server(): return` guard at the top of every authoritative mutator (grep-audited in CI-ish checklist before each milestone).
- [ ] Crew peers' RPC payloads are constructed from an allowlist of field names (`_rpc_receive_order` filter test in M2 exit criteria).
- [ ] All `MultiplayerSpawner` children are spawned with `spawnable_scene` set on host only.

---

## 5. Asset, Audio & UI Checklist

### 5.1 Diegetic Gauges & Manifest (information hierarchy)

| Info | Tower | Crew |
|---|---|---|
| Flight strip (ID, class, hangar) | Paper strip, physical desk stack | ❌ — only via panicked radio calls |
| Fuel type (Avgas/Jet-A) | Strip color tab + pump label | ❌ — pump nozzle color (green=Avgas / blue=Jet-A) is the only clue |
| Exact target fuel | Numeric on strip | ❌ — physical pump gauge (needle + tank stripes) only |
| Departure deadline | Strip clock + tower wall clock | ❌ — only via tower's PA/light-gun urgency + plane's own "ready" lights |
| Damage alerts | Icons on strip + radar blinks | ❌ — visible damage on the plane itself (leak spray, bent tip, smoking engine) |
| Taxiway radar | Radar screen (GLSL `radar_sweep.gdshader`) | ❌ |
| Delay/Shutdown Meter | Tower panel **and** crew-side? → **No.** Meter is tower + results-only; crew feels pressure via alarms | Meter visible to tower; crew sees rising alarm level (sirens, red wash light) as proxy |

> **Rule:** crew information is always (a) visible on the physical world (damage, gauge needle, nozzle color), or (b) spoken by a human. Never a tooltip, never a number on a non-diegetic HUD.

### 5.2 Light Gun (`LightGunRig.tscn`)

- [ ] Swivel arm: mouse-look limited yaw/pitch on a desk pivot (no free 360 spin)
- [ ] Three states: **green** (proceed/tow), **red** (stop/halt), **flashing red** (emergency/abort) — beam is a GLSL volumetric cone (`light_gun.gdshader`) with additive glow + lens flare sprite
- [ ] Beam affects crew only visually; tower *calls* the meaning over radio/PA (the gun is emphasis, not data)
- [ ] SFX: servo whir on swivel, click per state change, double-click for flashing mode

### 5.3 Tool Rack & Repair Kit

- [ ] Shared rack scene: hammer, spare towbar, clamps, jacks — each a carryable `Node3D` with grip point, world-space carry pose, and return-to-rack snap
- [ ] Tool ↔ fault mapping table (design-locked):

| Fault | Visual tell | Correct tool | Repair loop |
|---|---|---|---|
| Bent wingtip | Dented tip, drag mark | Jack (straighten) + hammer (tap true) | 2-stage: jack lift → 4 hammer hits |
| Fuel/oil leak | Spray particles + puddle decal | Clamp | Hold clamp 2 s + 3 quarter-turns (RMB taps) |
| Stalled engine | Smoke + cough loop | Hammer (percussive maintenance) | 6 hits, escalating comedy SFX; fails 1-in-8 → needs spare part run |
| Locked gear | Plane refuses to roll, gear strut stuck | Jack + spare towbar as lever | Jack under strut → towbar pry → 3 heaves (QTE-free, just rhythm) |

- [ ] Rack is shared & replicated (items are Synchronizer-owned; taking/returning = RPC + host mutation)
- [ ] Wrong tool = no progress + "thunk" SFX (never a silent no-op — comedy needs feedback)

### 5.4 Lighting & Mood Presets

- [ ] **Material contrast pass:** glossy (wet paint, fuel sheen, glass canopy) vs matte (rubber tires, concrete, flight-vest fabric) — enforced via shared material library, no per-scene ad-hoc materials
- [ ] Presets per hangar/level (`LightingPreset.tres`):
  - *Dawn shift* — long warm shadows, hangar floodlights still on, apron mist (god rays via volumetric fog)
  - *Overcast* — flat grey, bold color-coded props pop (yellow chocks, red fire points, green/blue fuel nozzles)
  - *Floodlit night* — tower beam, jet nav strobes, wet apron specular star field
- [ ] Jet engine wash: spotlight per running engine (Forward+ budget: ≤ 8 dynamic lights per frame — cull by distance)
- [ ] GLSL: `wet_apron.gdshader` (puddle normal + reflection fake), `heat_shimmer.gdshader` (behind running engines), `radar_sweep.gdshader` (tower), `light_gun.gdshader` (beam)

### 5.5 Audio Checklist

- [ ] Tug: diesel idle lugging under load, crank-start ritual (key-grind → cough → roar), reverse buzzer, jackknife squeal + metal clack on towbar over-limit
- [ ] Towbar: couple CLACK, strain creak proportional to towbar angle (pitch-shifted loop)
- [ ] Fuel: pump whir, hose slap, gauge needle tick, *wrong-nozzle* hissy fail
- [ ] Tools: hammer ring-on-metal, clamp ratchet, jack hydraulic hiss, percussive-maintenance comedy bonk ladder (6 escalating pitches)
- [ ] Jet: spool-up/down doppler-ish, idle rumble (drives engine-mask bus), stall cough
- [ ] Tower: PA loudspeaker reverb tail, megaphone crush, radio squelch open/close, desk-strip paper slide, alarm ladder as Delay Meter climbs (amber hum → red siren at 70% → klaxon + strobe at 90%)
- [ ] Comms SFX: PTT click, radio-jammed block cue, hangar-door muffle transition whoosh

### 5.6 UI (minimal by design)

- [ ] Lobby: 4–6 slots, role pick, invite code display, difficulty select (Easy/Medium/Hard)
- [ ] In-game: **Delay/Shutdown Meter** (tower panel + shared alarm state), radio indicator (PTT key + squelch overlay), light-gun state pip (tower only)
- [ ] Crew "no-HUD" audit: crew screens contain zero manifest-reading widgets; only PTT indicator + alarm wash light
- [ ] `ShiftResults.tscn`: per-flight table (on-time, fuel accuracy %, faults repaired, collisions), shift grade, meter freeze-frame
- [ ] `HostDisconnect.tscn`: as per R6
- [ ] Debug overlay (F12, disabled in shipping): ping, loss, host tick, sync bytes/s — for §6 tests only

---

## 6. Verification & Playtest Protocol

### 6.1 Automated / Loopback Tests

- [ ] **GUT unit tests** (run headless in CI-ish manual pass each milestone):
  - `test_towbar_joint.gd`: 60 s full-lock circles, no NaN/oscillation, separation < 0.3 m
  - `test_delay_meter.gd`: penalty stacking, clamping, 100% termination fires `shift_over` signal exactly once
  - `test_flight_order.gd`: state machine `INBOUND → … → DEPARTED/OVERDUE` transitions, illegal transitions rejected
  - `test_radio_squelch.gd`: 200 simultaneous-PTT fuzz trials → ≤ 1 grant
  - `test_manifest_filter.gd`: serialize crew-bound RPC payloads, assert no manifest keys (`fuel_type`, `target_fuel_liters`, `deadline_seconds` absent)
- [ ] **Loopback harness** (`scripts/testing/loopback_harness.gd`): boots a host + N fake players locally (headless where possible), scripts a full shift with deterministic RNG seed; replays identical seeds across runs and diffs the event log
- [ ] **Physics loopback:** tow a plane around the full apron loop 100× with scripted inputs; assert no tunneling, no stuck states, final pose within 1 m of target

### 6.2 Network Simulation Tests

- [ ] `/net_sim <latency_ms> <loss_pct>` console command applies to all peers in-process
- [ ] Matrix runs (each must not crash; quality bars below):

| Latency | Loss | Scenario | Pass bar |
|---|---|---|---|
| 0 ms | 0% | Full 6-player shift | No errors in log |
| 60 ms | 1% | 4-player shift, 10 tow runs | Plane desync < 0.5 m; tug responsive (blind-driver rating ≥ 3/5) |
| 120 ms | 3% | 6-player chaos harness | Zero crashes; squelch fuzz still exact; no stuck towbars |
| 300 ms | 10% | Radio-only session | Voice intelligible enough for callouts; squelch cues fire on dropout |

- [ ] **Chaos harness** (`stress_harness.gd`): 6 scripted bots — 5 tug drivers running randomized tow loops + 1 tower bot issuing light-gun states; runs 10 min at 60 ms/1%; asserts host frame time p99 < 20 ms, memory delta < 150 MB

### 6.3 4–6 Player Stress Checks (live playtest)

- [ ] **Roles full:** 1 tower + 5 crew, 3 hangars, Hard config — 3 shifts; log every meter event and confirm each failure was player-visible-caused (no "invisible" penalties)
- [ ] **Roles minimal:** 2 players (tower + 1 crew) on Easy — confirm the game is *possible but brutal* (this is the co-op floor, not a solo game)
- [ ] **AFK test:** one crew player goes AFK 90 s mid-shift — meter must punish (unfueled plane) but not instantly wipe the team; remaining players can still communicate the situation
- [ ] **Grief/chaos test:** crew rams the tug into parked planes repeatedly — collisions must feed the meter, spawn localized faults, and never soft-lock a plane (every fault stays reachable/repairable)
- [ ] **Join/leave mid-shift:** friend joins at minute 5 (gets a role if free slot, else spectator-to-crew handoff on leave); friend leaves host's session cleanly; rejoin works once
- [ ] **Host migration n/a (v1):** confirm host-disconnect screen instead — every client within 3 s, no orphaned voice
- [ ] **Voice stress:** all 6 players talking + 2 jets running near hangar — masking math holds (no voice channel clipping/overload), radio squelch still arbitrates correctly under load

### 6.4 Bug-Triage Notes (running log — append findings here)

Template for every filed bug:

```
ID: TP-###
Severity: blocker | major | minor | polish
Repro: seed + steps (e.g., "/net_sim 120 3; couple towbar at 30°; full-lock left")
Observed / Expected:
Authority suspect: host | client | both | n/a
First-seen milestone:
Fix owner / status:
```

Standing triage rules:

- [ ] **Any physics divergence between host and client is a blocker** — never patch visuals only; fix authority or interpolation.
- [ ] **Any manifest leak to a crew client is a blocker** — security of the information asymmetry is a feature, test it every milestone (`test_manifest_filter.gd`).
- [ ] **Jackknife/towbar instability**: check (1) mass ratio, (2) joint damping vs angular velocity, (3) sync rate vs input rate — in that order; log which fixed it.
- [ ] **"Unfair" meter hits**: every penalty must have a diegetic cause traceable in the results screen; if a playtester can't name why the meter moved, it's a bug.
- [ ] **Audio priority under load**: if buses clip at 6 players, fix bus compression/masking first, volume second.
- [ ] Every playtest session ends with: seed logged, chaos-harness log attached, triage rows added to this section.

### 6.5 Definition of Done (v1.0)

- [ ] All M0–M3 exit criteria green
- [ ] Zero blockers, zero major bugs open
- [ ] 6-player Hard shift completes end-to-end on a clean Windows build with 5 joiners via invite code
- [ ] 30-minute soak: no memory growth > 150 MB, no frame-time p99 > 25 ms host-side
- [ ] All code GDScript + GLSL shaders only; no C#; no third-party networking plugins
- [ ] PLAN.md updated: this file becomes the record of what shipped vs. what slipped

---

*End of plan. Next action: Milestone 0 scaffold — create `project.godot`, folders per §2.2, and the tug + towbar greybox.*
