# project_chimichanga — working rules

3D Godot game. Read this whole file before changing anything.

## Engine facts (verified on this machine)

- Engine: **Godot 4.7.2 stable.arch_linux**, binary `/usr/bin/godot`.
  Standard build — **no C#/.NET/mono**; do not suggest C# addons or `.csproj`.
- Renderer: **Forward+** (`config/features = 4.7, Forward Plus`).
- Physics: **Jolt Physics** (`[physics] 3d/physics_engine="Jolt Physics"`).
- Project file: `project.godot` at repo root; do not hand-edit unless a key is
  verified against the engine (e.g. `[editor_plugins] enabled=...`, not `plugin_enabled=`).

## Layout

    project.godot            engine settings (+ editor_plugins enable line)
    icon.svg                 project icon
    scenes/                  .tscn scenes (Main.tscn is the entry scene)
    scripts/                 .gd scripts
    assets/                  art/audio/data assets
    addons/godot_ai/         godot-ai MCP bridge addon — DEV TOOL, see below

Create `scenes/`, `scripts/`, `assets/` folders when first needed; keep names
snake_case for files, PascalCase for node/scene names, `snake_case` for
variables/functions/signals.

## The MCP bridge (godot-ai 4.4.1)

Chain: OpenCode → `godot-ai attach` (stdio) → python server (`127.0.0.1:8000`
HTTP, `:9500` WS) → the **GUI editor** process. Every MCP tool needs a live
editor. Check before using the tools:

    pgrep -a -f "godot --path"          # want the GUI editor process
    ss -ltnp | grep -E ":(8000|9500)\b"  # want both listeners

Start it (telemetry opted out) with:

    cd ~/Projects/project-chimichanga && GODOT_AI_DISABLE_TELEMETRY=true godot --path . --editor

Telemetry opt-out is the env var above or the dock's Settings-tab switch; the
launch that started the current server already opted it out.

If the tools are missing/errors, do not guess around it — report that the editor
is not running, and use the headless gate below instead.

### Session handoff gotchas (learned on 2026-11-15)

- The session id embeds the editor PID, so it changes whenever the editor is
  restarted. `PLUGIN_DISCONNECTED` right after an editor restart is usually
  transient: call `session_manage(op="list")`, then pass the returned
  `session_id` explicitly on later calls rather than assuming one session.
- If the plugin's server dies while an OpenCode `attach` bridge is alive, that
  bridge can spawn its own server and squat on `:8000`/`:9500`; the editor's
  plugin then cannot authenticate. Restart the editor — the plugin reclaims the
  endpoint (capability record `~/.config/godot-ai/capabilities/http-8000.json`).
- Main scene key is `application/run/main_scene`, set with
  `project_manage(op="set_main_scene", params={path: ...})`;
  `project_manage(op="settings_get")` needs that exact key.

### Godot 4.7 / gameplay gotchas (learned on 2026-11-18, M2)

- Mouse-look: Godot 4 renamed `Input.get_relative_mouse()` to
  `Input.get_last_mouse_velocity()` (verify with `api_manage(op="get_class")`
  against the live editor before guessing any class method).
- A root script's `_init()` runs before an *instanced* sub-scene's children
  exist, so `get_node("Pitch")` in `_init()` on the Player root throws at game
  start. Fetch nodes lazily on the first `_process()` frame instead.
- Batch sub-commands take plugin command names (`create_node`, `delete_node`,
  `set_property`), not MCP tool ids (`node_create`, ...). Bad batch keys roll
  the whole batch back — create `.tres` materials before any `material_assign`.
- `CylinderMesh` has no `radius`; use `top_radius`/`bottom_radius` (+ `height`).
- `Light3D` uses `light_energy`/`light_color`, not `energy`/`light_color`.
- Playtest loop: `project_run(mode="main", autosave=true)` →
  `game_manage(op="debug_status")` (`game_status.status == "live"`) →
  `editor_screenshot(source="game")` → `project_manage(op="stop")`.

### Godot 4.7 / MCP gotchas (learned on 2026-11-18, M3)

- A failed `undo: true` batch can roll the editor UndoRedo stack back *past*
  earlier `script_patch`/`script_create` writes, silently reverting files on
  disk. After any failed batch, re-read touched scripts from disk before
  continuing; prefer `undo: false` and re-verify each batch result.
- All script edits while the editor runs should go through MCP
  (`script_patch`/`script_create`), never shell/file edits: the editor buffer
  and disk diverge otherwise (editor later overwrites disk with its stale copy).
  `script_create(overwrite: true)` rewrites a file atomically in both.
- Editor refuses writes while playing (`EDITOR_NOT_READY: editor_state=playing`)
  — `project_manage(op="stop")` first, then patch, then relaunch.
- Game-side expression eval is `editor_manage(op="game_eval", params={code})`,
  not `game_manage(op="eval")`; static typing means `find_node`/`get_children`
  results need `as StaticBody3D` before `.health`-style member access.
- Backgrounded/unfocused game window freezes the loop: `debug_status` shows
  `state.loop_live == false` (eval then fails with EVAL_GAME_NOT_READY).
  Stop and relaunch the run to regain focus.
- `game_manage(op="input_sequence", params={steps: [{action, at_frame,
  pressed?}], settle_frames})` drives reproducible frame-timed input via
  `Input.action_press`, so `is_action_just_pressed` fires normally.
- GDScript: `for x in coll:` (never `:=` in a for header).

### Godot 4.7 / MCP gotchas (learned on 2026-11-18, M4)

- ProgressBar *display* is driven by `ratio` (0..1), not `value`; plain
  `set_property` on `ratio` works, `begin_stylebox` is not a property — bar
  colors come from `theme_manage(op="stylebox_override", slot="background"|"fill")`.
- The plugin's UndoRedo rollback can silently revert files on disk *below* the
  last commit after a failed batch/patch. Before continuing any milestone,
  `git diff` touched files; if they regressed, `git checkout HEAD -- <file>`
  then re-apply small targeted edits. Never trust a file right after a failed
  MCP write.
- The GUI editor keeps a stale in-memory copy of externally-edited scripts
  (its buffer may lag disk by a whole milestone). The *game process* loads from
  disk, so disk edits are testable via `project_run` immediately — but keep
  editor-side MCP writes minimal and re-verify with `script_manage(op="read")`
  before patching against an anchor.

### Godot 4.7 / gameplay + MCP gotchas (learned on 2026-11-18, M5: ghoul + player HP)

- 4.7 renamed the action-press API: `Input.map_action` does NOT exist; the
  calls are `Input.action_press(name)` / `Input.action_release(name)` (it is
  on `Input`, not on `InputMap`).
- `game_manage(input_sequence)` pressing "cast" does NOT fire the mouse-button
  cast in-game (mana/cd untouched). Drive casts from `game_eval` with
  `Input.action_press("cast")` + settle + `action_release`.
- eval/GDScript traps in this build: `String(...)` constructor rejects an
  already-String arg (use the `str()` global); no `?:` ternary (use `a if c
  else b`); `get_child("Name")` wants an int — use `get_node("Name")` held in
  a `Variant`-annotated var (`var v: Variant = cs.get_node("Player")`) so
  dynamic member calls compile; `:=` inference fails on `load()`/`.instantiate()`/
  `get_node()` — use `=`.
- Second instance of a PackedScene gets an auto-name like
  `@CharacterBody3D@3`; iterate children by class
  (`if n is CharacterBody3D and v.name != "Player"`), not name prefix.
- Player HP: `HP_MAX 100`; `take_damage()` → `_respawn()` teleports to
  PlayerSpawn `(0,0,13)` + `(0,1.2,0)` and resets hp/yaw/pitch/velocity.
  Full lose screen deferred to M10.
- Ghoul greybox: CharacterBody3D chaser `HEALTH 40` (darts 34 → 2 hits),
  `TOUCH_DAMAGE 12` cooldown-gated; lunge band 2.2–5.5 m (SPEED 3.1,
  LUNGE_SPEED 7.2, LUNGE_CD 2.4); finds the player via
  `get_tree().current_scene.get_node("Player")` (no groups); death = queue_free.
- `scene_manage(op="create")` params are `path`/`root_type`/`root_name`;
  `script_attach(path, script_path)`; batch sub-commands are plugin names
  (`create_node`, `set_property`, `delete_node`, ...). `scene_save` persists
  editor memory; a play session's autosave did NOT inject eval-spawned ghouls
  into Main.tscn (diff-verified clean).
- Arena cover: `Pillar1..4` StaticBody3D direct children of /Main (x=15,
  z=-12-6i). Ghoul LOS/nav deferred: collision blocks them against walls.
- `EVAL_GAME_NOT_READY` recurs whenever the game window idles between MCP
  calls — recover with `project_manage(stop)` + `project_run` and keep one
  whole verify chain inside a single bridge call.

### Godot 4.7 / gameplay gotchas (learned on 2026-11-18, M5: wave director)

- Node lookups from a node are RELATIVE to that node: `get_node("SpawnPoints")`
  inside `WaveDirector` searched the director's empty subtree and returned
  null, so waves ticked with zero spawns. Siblings need `get_node("../Name")`.
- Alive tracking uses `is_instance_valid(ref)` plus
  `is_instance_valid(e) and (e as Object).is_inside_tree()`; a `queue_free()`d
  ghoul invalidates its stored ref, so waves clear on real kills only.
- Kill-clear testing over MCP uses the same entry point as darts:
  `v.take_damage(999.0)` on each non-Player `CharacterBody3D` via
  `game_eval`, then re-read `WaveDirector._wave/_state/_alive_count()`.
- Verified end-to-end: 5 waves (`PER_WAVE=[2,2,3,3,4]`, `SPAWN_GAP=0.9`,
  `WAVE_GAP=4.0`) advance `wave=0..4`, and after wave 4 clears
  `_state==3` and `GateNorth` reports `gate=false` (room exit unlocked).

### Godot 4.7 / gameplay + MCP gotchas (learned on 2026-11-18, M6: cultist + bolts)

- `:=` inference fails on Variant-derived expressions (`var to := pl.global_position
  - global_position`, `var dist := to.length()`, `var tgt := pl.global_position + …`):
  annotate explicitly (`var to: Vector3 =`, `var dist: float =`). The analyzer cannot
  infer types through dynamic Variant member calls.
- `node_set_property` takes singular `property` + `value` keys; a `properties` dict
  is rejected.
- Inline scene sub-resources via `resource_manage(op="create", params={type,
  properties, path, property})` (SphereMesh→`mesh`, CapsuleShape3D→`shape`);
  inline materials via `material_manage(op="apply_preset", preset="emissive",
  node_path=...)`. `node_set_property` on Color/float props accepts plain dicts/numbers.
- Projectile greybox without collision shapes: `Node3D` + distance-based hit test
  vs the player eye + `translate(-transform.basis.z * SPEED * delta)`; no
  `Area3D`/`CharacterBody3D` needed for a dodgable bolt.
- Wave director mixed spawns: `SPAWN_TABLE` = array of String-name rows keyed to
  `preload()`ed scenes + `_in_wave` per-wave index; keep both `preload()`s static
  (inside the branch) so the analyzer resolves them.
- Cultist greybox: `HEALTH 30` (dart `DAMAGE 34` = one-shot), fight band
  MIN_DIST 7 / MAX_DIST 13 m, casts at CAST_RANGE 20 with CAST_CD 2.3, lead
  LEAD 0.3; bolt SPEED 19, DAMAGE 15, HIT_DIST 0.95, LIFETIME 3.0.
- HP drops in playtests mix bolt (15) and ghoul touch (12) sources — attribute
  before claiming a damage path is verified (a 24-pt drop was 2 ghoul touches).
- Kill-clear works through the same entry point as darts:
  `v.take_damage(34.0)` on the Cultist → `queue_free` → `_alive_count()` prunes
  → director advances wave and `GateNorth` logic unchanged.

### Godot 4.7 / MCP gotchas (learned on 2026-11-18, M6: damage vignette)

- Full-screen HUD overlay: ColorRect as LAST child of `Hud`, `anchor_right`/`anchor_bottom`
  = 1.0 with all offsets 0 → viewport rect; set `mouse_filter` = 2 (IGNORE) so it never
  swallows clicks.
- ShaderMaterial `.tres` via `material_manage(op="create", type="shader", shader_path=…)`;
  assign to a CanvasItem with `op="assign"` `slot="canvas"` (property `material`).
- Runtime uniform push: `(rect.material as ShaderMaterial).set_shader_parameter("flash", v)`
  each `_process` frame; heat `_vig` set in `take_damage()`, decays `delta * 1.6`.
- A `script_patch` can land with wrong indentation that a *stale-passed* gate missed —
  after every patch, re-gate and inspect the diff with `cat -A`; a mis-indented line is
  a parse error even when the previous gate passed on pre-patch contents.
- A full rescan (`filesystem_manage op="scan"`) makes newly created `res://assets/`
  files known to the editor before `shader_create`/material `create` reference them.

### Godot 4.7 / MCP gotchas (learned on 2026-11-18, M7: room 2 + chained directors)

- Per-instance scene config must be `@export var` — plain `var` members are not
  node properties and `node_set_property` rejects them (PROPERTY_NOT_ON_CLASS).
  A second director = new root Node3D + `script_attach` + `@export` overrides
  (`spawn_group`/`wait_gate`/`open_south`/`open_gate`), not a second PackedScene.
- Chain polling: `queue_free()`d gate drops out of the tree, so the next director
  waits on `get_node("../" + wait_gate) == null`; `_open_south()` runs once because
  `_state` leaves 0 right after. `wait_gate=""` (Entry) starts immediately.
- Room 2 Armory: floor z −22.6..−46.6, 7 m walls, north wall z=−46.3 with closed
  `GateArmNorth`; old `GateEnd` (corridor stub) doubles as the Armory's south door,
  freed at WaveDirector2 activation; `SpawnPoints2` Spawn5..9; root `Pillar1..4`
  relocated inside as cover (they had been floating east of the crypt wall).
- `batch_execute`: `undo` defaults to TRUE — pass `undo: false`; a failing command
  stops the batch at that index (earlier successes stay applied). Sub-keys are
  plugin names: `create_node` {type,name,parent_path} (parent_path "/Main/...",
  root = "/Main"), `set_property` {path,property,value}, `delete_node` {path}.
- `set_property` vector values are dicts {x,y,z} on "position"/"global_position"
  ("transform" wants {basis,origin} — avoid it). `material_override` accepts a
  "res://....tres" string directly.
- `resource_manage(op="create")` writes INLINE sub-resources of the OPEN scene:
  `path` = scene-relative node path ("/Main/.../col"), `property` = slot
  ("shape"/"mesh"); BoxShape3D/BoxMesh want `properties: {size: {x,y,z}}` (flat
  x/y/z keys → PROPERTY_NOT_ON_CLASS).
- `game_manage op="next_frame"` takes NO params (single frame). Advance time with
  `input_sequence` {steps:[{action,at_frame,pressed}], settle_frames:n} (pressed:false
  released step just advances frames).
- Launch race: "game is still starting / helper not registered" right after
  `project_run` is transient — retry the eval chain. Errors flagged
  `recent_errors_may_predate_run=true` can be stale noise: check file:line before
  chasing them (a reported `player.gd _init` line was a fixed pre-M2 crash).
- Light3D props were renamed for physically-based lighting: `li.energy = x` fails
  at runtime ("Invalid assignment of property or key 'energy'"); use
  `li.light_energy = x` (also `light_intensity_lumens`/`light_intensity_lux`,
  `light_color`). Discover actual names via `li.get_property_list()` in game_eval.
  `Object.set_property` does NOT exist on instances at runtime (editor-only).
- Far rooms (z < ~−80) sit past the entry DirectionalLight3D's shadow reach and
  render near-black greybox. To viewport-verify, add a temporary
  OmniLight3D via game_eval (`light_energy ~30`, `omni_range ~25`): runtime-only,
  never saved to disk. At 2.0 energy/40 m range the wash is too dim; 30 reads.

### Godot 4.7 / MCP gotchas (learned on 2026-11-18, M8: spell roster + Frostbolt)

 - Code-side input ACTION registration is a dead end in 4.7: assigning an
   `int` to `InputEventKey.key_code`/`physical_keycode` at runtime raises
   "Invalid assignment of property or key 'key_code' ... on InputEventKey"
   even when the param is annotated `: Key` — the gate passes but the LIVE
   game breaks (loop freezes right after `_reg_one` runs). Drop runtime
   `InputMap.add_action` for cycling; poll keys directly:
   `Input.is_key_pressed(KEY_F2)` (+ a `_cyc_held` one-step-per-press latch).
   `KEY_F2` enum compiles bare in script.
 - `game_eval` calling a nonexistent member (`Engine.get_frames_done()`,
   `SceneTree.physics_frames`) hits a debugger break in the LIVE game:
   the loop stalls and every later call returns EVAL_GAME_NOT_READY. Probe
   only with verified expressions (e.g. `pl.global_position.z`), and if a
   break is reported, `project_manage(op=stop)` + relaunch.
 - `execute` MCP chains ABORT at the first failing tool call even when the
   JS guards check `r.error` — the plugin THROWS. Wrap every attempt in
   try/catch (`async function ev(code){ try {...} catch(e){...} }`).
 - Mana regen can MASK a successful cast: 22/s regen refills to MAX ~1.1 s
   after a 24-cost cast, so a late mana read shows 100. Verify casts by
   reading `_mana` + `_cast_cd` in the SAME eval right after the press, and
   scan projectile nodes immediately (they despawn on hit within ~0.3 s).
 - Enemy death REMOVES the node: to verify status effects (slow timers),
   set `health = 9999` before the test cast, else the ghoul vanishes and
   the slow fields are unobservable.
 - Frostbolt hit path (verified live): Area3D at engine default layers
   collides with CharacterBody3D via `get_overlapping_bodies()`; duck-typed
   `take_damage` + `apply_slow` on overlap; ghoul chase speed = base 3.1 x
   `_slow_f` 0.45 ≈ 1.4 m/s while `_slow_t` > 0, decays to normal after 2.5 s.
 - `input_sequence` steps REQUIRE a registered `action` string; raw `key_code`
   steps are rejected (INVALID_PARAMS). Physical-key polling (F2/F3) can only
   be live-proved with real key presses — accept compile + manual proof.

### Godot 4.7 / gotchas (learned on 2026-11-18, M8: chainlightning)

 - Long single-shot file writes degenerate here: content payloads with many
   similar short lines (comment runs) blow the output-token limit mid-call.
   Fix: chunked write/edit (< ~20 lines per call, minimal comments) plus a
   python scrub for runs already injected into files.
  - `var best_s := 1.0e18` infers as INT in 4.7; comparing a float against
    it aborts the LIVE game ("Trying to compare int (best_s) with float")
    despite a passing gate. Annotate: `var best_s: float = 1.0e18`.
 - `Node.get_child_count()`/`get_children().size()` vs engine's
   `get_child_count` — use `get_children().size()` in game_eval (safe).
 - Hitscan spells need no Area3D: chainlightning.gd (Node3D) resolves its
   chain on the FIRST `_process` tick via a `_ready` latch (spawn transform
   is final by then), damages via duck-typed `take_damage`, draws MeshInstance3D
   cylinder segments as CHILDREN (freed with the node on its LIFE timer).
 - `MeshInstance3D` has NO `material` property: `seg.material = MAT` passes
   the gate but breaks the LIVE game ("Invalid assignment of property or
   key 'material' ... on MeshInstance3D" → EVAL_GAME_NOT_READY loop).
   Assign `material_override` instead.
 - Verified live (2026-11-19, honest re-run after the material_override fix):
   wave spawns are GRADUAL — Entry Crypt had 0 then 2 ghouls at boot; a cast
   with no targets is a no-op (0 segments), so poll before casting. With 2
   ghouls teleported to 4.0/5.5 m ahead (`health = 9999`): cast slot 2 →
   `_mana` 100→70 and `_cast_cd` 0.783 in the SAME eval, `ChainLightning`
   node with 2 segment children, both ghouls read exactly 9989 (−10 x2,
   bounce confirmed). Fresh screenshot: yellow glowing bolt; the first
   segment reads as a near-wide teardrop because the spell spawns at
   camera − 0.6 m and foreshortens toward the eye.
 - wave_director.gd:87 sets `global_position` before `add_child` (node not
   in tree yet): engine prints "Condition `!is_inside_tree()` ... Returning:
   Transform3D()" but placement still resolves correctly (Main root is
   identity). Pre-existing log noise in every run, harmless.

### Godot 4.7 / gotchas (learned on 2026-11-19, M8: firestorm AoE spell)

 - GDScript 4 RESERVES `_init` as a virtual method: a helper named `_init()`
   is auto-called at script-instance creation, BEFORE the node enters the
   tree: reading `global_transform` there logs `!is_inside_tree()` and
   returns identity (AoE aimed at world origin), and the explicit call from
   `_process` ran it twice (double-spawned child). Gate passes clean; only
   the LIVE game shows it. Rename such helpers (`_setup`).
 - firestorm.gd verified pattern: Node3D lobbed projectile, `_from.lerp(_to,
   _t)` + `ARC * sin(_t * PI)` parabola; explodes at `_t >= 1.0`; AoE = duck
   -typed `take_damage` on current_scene CharacterBody3D children within
   AOE_RADIUS of `_to` (no Area3D); flash = flat sphere MeshInstance3D
   (scale 3.0/0.6/3.0, material_override); `_life = minf(_life, FLASH)` on
   explode keeps the blob ~0.6 s before queue_free.
 - Stale-UID hazard: MCP scene_save embeds script `uid://...` in the .tscn
   before the editor registers the new .gd.uid file; the game then logs
   "invalid UID ... using text path instead" (works via fallback, noisy).
   Fix: filesystem_manage(op="scan") on the editor after writes, before the
   next project_run; log is then clean.
 - Verified live (2026-11-19, after _init->_setup sed, gate=0): fresh run +
   temp runtime OmniLight (30/25 at 6 m fwd, never saved) to light dark FX;
   2 ghouls teleported 9.0-9.5 m ahead (health=9999); cast slot 3 -> _mana
   100->60, _cast_cd 1.033 same-eval (40 cost / 1.2 s cd); Firestorm node
   had exactly 2 children (orb + flash, single _setup); both ghouls 9999->
   9974 (-25 AoE x2); screenshots: orange orb at arc apex above both ghouls,
   then flat orange ground-disc flash centered on impact point, both inside.

### Godot 4.7 / gotchas (learned on 2026-11-19, M9 1/3: reskin-in-place PBR swap)

  - M9 scope (user-approved): RESKIN IN PLACE — room layout, collision, spawn
    logic untouched; only the 3 greybox materials got CC0 PBR textures.
    Pack: Poly Haven (CC0) 2k jpg sets in `assets/textures/` (see CREDITS.md):
    `stone_block_wall` (Fortress & Castle Walls, 2.1 m physical coverage ->
    walls + pillars), `large_grey_tiles` (Flagstones, 3 m -> floor). Triplanar
    `uv1_scale` = 1/coverage: wall 0.48, floor 0.33, pillar 0.5.
  - 4.7.2 VERSIONS the UV property names: `uv1_triplanar`, `uv1_world_triplanar`
    (world-space: separate BoxMesh segments of one wall tile seamlessly),
    `uv1_scale`, `uv1_offset`. The bare `uv_triplanar` / `uv_scale` names do NOT
    exist on this build.
  - Invalid property names in a `.tres` are SILENTLY IGNORED by the resource
    parser: no log line, gate passes, texture loads but tiling does not. Caught
    only by runtime reflection over `get_property_list()`.
  - game_eval reflection hazard (again): direct access to a nonexistent member
    (`m.uv_triplanar`) BREAKS THE LIVE GAME at a debugger break; subsequent
    calls return INTERNAL_ERROR/paused. Recovery = project_manage(stop) +
    project_run relaunch. Probe materials strings-only:
    `for p in m.get_property_list(): hits.append(String(p.name))` then
    membership-check wanted names against `hits`.
  - api_manage(get_class) returns EMPTY properties for materials — useless for
    discovering property names; grep the live game's get_property_list() instead.
  - Texture `.import`s (uid-bearing) are committed; `.tres` ext_resources
    reference texture uids parsed from the generated `.import` files. Editor
    stop + filesystem_manage(scan) after texture drops registers them.
  - Verified live (2026-11-19): first attempt used invalid `uv_triplanar`/
    `uv_scale` keys — screenshot showed textures but NOT seamless tiling, and
    logs had zero warnings (the silent-drop gotcha); reflection then revealed
    the real `uv1_*` names; sed-patched the 3 `.tres` (uids preserved); fresh
    run: reflection returned ["true", ["uv1_triplanar","uv1_world_triplanar",
    "normal_texture","roughness_texture"]], screenshot showed seamless flagstone
    floor, block-relief walls (normal map), darker columns; logs clean.
  - M9 2/3: iron_gate.tres reskinned with `rusty_metal_02` (Poly Haven, 1 m
    coverage, uv1_scale 1.0, metallic 0.35, dark tint) — shared by gates AND
    torch bases. New `scenes/torch.tscn` (base = CylinderMesh from
    `assets/meshes/torch_base.tres`, flame box = `torch_flame.tres`, OmniLight
    2.4/9.0) with `scripts/torch_flicker.gd` attached to the SCENE ROOT (every
    instance runs its own flicker — no per-instance attach needed).
  - MCP node-path gotcha: once an existing scene is the edited one, node tool
    paths need the scene-root prefix: parent_path "/Main/Torches", NOT "/Torches"
    (NODE_NOT_FOUND). A freshly scene_manage-created scene's root takes parent
    path "". node_set_property value shapes: Vector3 -> {x,y,z} object, Color
    -> {r,g,b,a}, resources -> "res://..." string.
  - batch_execute takes RAW plugin command names ('create_node'), not MCP tool
    names ('node_create') — calling the MCP tools directly in a loop is simpler.
  - torch_flicker.gd (lazy _setup in _process): binds OmniLight3D child + Mesh
    named "flame", captures authored light_energy as base, lerps energy target
    toward randf_range(0.7,1.25) at per-instance speed randf_range(4,8); flame
    scale.y wobble. 22 instances + 8 existing entry torches (script_attach on
    the 8 pre-existing inline roots; Editable Children not needed for root
    attach).
  - Verified live (2026-11-19): Torches container 8 -> 30 children; Torch0
    light_energy 2.3086->2.2960 across 30 physics frames (flicker alive);
    TArm0/TSan15 instance lights 2.31/2.22 (independent phases, base 2.4);
    screenshots (player teleports, runtime-only): entry crypt dark with warm
    flicker pools, armory/catacombs/sanctum each torch-lit flagstones, gate
    close-ups show rusty plate on Armory gate + Sanctum win-gate; logs only
    pre-existing wave_director :87 noise.
  - M9 3/3: enemy reskin IN PLACE — only `scenes/ghoul.tscn`/`scenes/cultist.tscn`
    touched (scripts, collision, spawn logic untouched). New materials:
    `ghoul_hide` (reuses rusty_metal_02, sickly-green tint 0.55/0.62/0.5,
    uv1_scale 0.3, metallic 0), `cultist_robe` (brown_leather 0.4 m coverage,
    dark-red tint 0.5/0.32/0.3, uv1_scale 0.5), `eyes_ghoul`/`eyes_cultist`
    emissive-only (near-black albedo, emission_energy_multiplier 4.0 — keys
    cross-checked against proven flame.tres/frost.tres). Shared
    `assets/meshes/eye_bar.tres` BoxMesh 0.34/0.08/0.04 eye-bar nodes.
  - Poly Haven API gotcha: AR-map variants (leather_red_02/03) have NO "Diffuse"
    file kind (KeyError on the naive Diffuse lookup) — pick assets whose /files
    kinds include Diffuse+nor_gl+Rough jpgs (brown_leather, fabric_leather_02).
  - Enemy scene surgery via MCP: scene_open -> node_create under "/Ghoul"/"/Cultist"
    (root prefix!) -> node_set_property -> scene_save; re-read saved .tscn from
    disk to review. Hand-written uid-less primitive .tres (eye_bar.tres)
    referenced path-only in MCP-saved scenes — accepted torch.tscn precedent.
  - Editor CANONICALLY re-saves hand-written .tres when a scene loads them:
    drops default-valued props (uv1_scale = Vector3(1,1,1) omitted), load_steps,
    reorders props. Semantics kept; check `git diff` of such files, do not panic.
  - eval-spawned enemies cast at once -> per-frame cultist.gd:63/65
    `!is_inside_tree()` + look_at noise: SAME benign set-before-add_child
    pattern as wave_director :87 (bolt parented to identity root on :66;
    logger reports ~2 lines early). NOT a regression — and proves the
    post-reskin cultist cast path still runs.
  - Runtime OmniLight accumulation gotcha: eval-added lights PERSIST in the
    same live run (they stack; a second one backlights enemies -> dark fronts;
    25/20 washes fog near player). For a clean shot: fresh run
    (project_manage stop + project_run), ONE frontal light energy 10 / range 8.
  - Reflection probe proves VALUES parsed, not just key presence: get_property_list
    enumerates every class property regardless of set values — read typed
    members via the Variant handle instead (m.albedo_texture != null, m.uv1_scale,
    m.emission); a WRONG member name still breaks the live game.
  - Verified live (2026-11-19): probe -> [true, true, (0.5,0.5,0.5), true,
    (0.45,0.75,1,1)]; close-up shot (eval-spawned ghoul/cultist at +-0.9/-2.4 m,
    one 10/8 light): ghoul mottled rust-green hide + orange eye bar, cultist
    grained dark-red leather + icy-blue glowing eyes; earlier dim-ambient shot
    showed both eye bars glowing at distance; fresh-run logs clean.

### Godot 4.7 / gotchas (learned on 2026-11-19, M10 1/3: defeat state)

 - M10 1/3 scope: lives 5, checkpoint respawn, `YOU DIED`/`GAME OVER`
   overlays. player.gd: `_lives` 5, `_cp` (0,0,13), `_end_t` 2.5 s fade.
   Checkpoint ladder in `_physics_process` (sequential ifs z<-22/-52/-80
   → cp (0,0,-23.8/-54.8/-85.8), deepest rung wins; Entry Crypt spawn z=13).
   `_respawn()` teleports to `_cp + (0,1.2,0)` — PlayerSpawn lookup deleted
   (`_cp` init (0,0,13) = same spot; M5 silent-respawn path replaced).
   take_damage: `_lives -= 1`; >0 → `_show_end(1)` + respawn; 0 → lives=5,
   cp=13, `_show_end(2)` + `_respawn()` — respawn in the GAME OVER branch is
   REQUIRED: standing at the death z the next ladder tick re-arms `_cp`
   there, silently nullifying the run reset (caught by eval readback:
   cp=(0,0,-85.8) right after the cp=13 write).
 - Label font size: `font_size` is NOT a property (PROPERTY_NOT_ON_CLASS);
   the override path is `theme_override_font_sizes/font_size`.
 - Bottom-anchored Label gotcha: `anchor_bottom = 1.0` alone is not enough —
   `anchor_top` must also be 1.0, else the rect stretches from y=-30 (off-
   screen top) and top-aligned text renders invisible. Caught because
   `LIVES 4` was missing from a 1152 px capture; fixed via node_set +
   scene_save (tscn tail shows anchor_top = 1.0, preset 2).
 - game_eval trap: multi-line code returns the LAST value ONLY with an
   explicit `return`; a bare trailing expression gives `result:null`. Chained
   `get_node(...)._member` fails to compile (analyzer types get_node as Node)
   — keep the `var pl: Variant =` holder. Never guard a side effect with
   `pl.take_damage(999.0) if false else 0`: GDScript conditionals evaluate
   ONLY the selected branch, so the kill never ran (readback showed lives
   unchanged, EndLabel ""). Correct: bare statement + `return 0`.
 - editor_screenshot: `max_resolution` (0 = uncapped) — 640 preview
   down-scales a 1152x648 window too far to read 16 pt HUD labels.
 - Verified live (2026-11-19, gate=0): fresh run; teleport z=-90 + 12-frame
   settle → `_cp` "(0,0,-85.8)" (ladder); kill → lives 4, EndLabel "YOU DIED",
   pos (0,0.96,-85.8) (cp respawn, not death z); shot: red YOU DIED fading
   over dark rect + "LIVES 4" bottom-left; `pl._lives = 1` → kill → lives
   reset 5, cp "(0,0,13.0)", pos (0,0.96,13) (Crypt teleport), EndLabel
   "GAME OVER"; shot: grey GAME OVER over the crypt + "LIVES 5". Overlay
   HUD nodes (EndRect/EndLabel/LivesLabel) appended AFTER Vignette in
   Player.tscn so they draw on top; loop_live true, no new log noise.

### Godot 4.7 / gotchas (learned on 2026-11-19, M10 2/3: victory state)

 - M10 2/3 scope: victory alcove beyond the Sanctum win gate + Area3D
   win trigger + gold VICTORY overlay. `Alcove` Node3D container in Main.
   tscn: StaticBody3D Floor (0,-0.25,-116.6, 11.2x0.5x9.0)/WallN (0,3.5,
   -120.8)/WallE+WallW (±5.3,3.5,-116.4)/Ceiling, BoxShape3D+BoxMesh
   inline sub-resources, `material_override` stone_floor/stone_wall .tres
   (M9 PBR). Interior x ±5.0, z -120.5..-112.1; gate opening x
   ±2.2 height 5.2 walkable; WinTrigger Area3D (0,1.6,-116.5) BoxShape3D
   9.8x3.2x8.2 covers the whole interior so walking through the freed
   gate lands in it (WaveDirector4 `open_gate="Gates/GateSanctNorth"`
   queue_frees the gate after wave 5 — victory needs no teleport).
   `scripts/win_trigger.gd`: `_physics_process` polls `get_overlapping_
   bodies()` (Area3D<->CharacterBody3D pattern proven by frostbolt),
   matches `b.get_name()=="Player"`, `_won` flag fires `show_victory()`
   once. Torches TAlc1/TAlc2 = torch.tscn instances at (±3.2, 3.4,
   -120.2); y=3.4 is the wall-mount convention (TArm0).
 - UndoRedo rollback bit AGAIN, at script level: the `script_patch`
   adding `show_victory()` landed ok but was silently rolled back on
   DISK by the many undoable node_create/resource_manage calls that
   followed in the same increment (file tail ended at `_show_end`,
   grep no hit). Live game then hit `pl.show_victory()` -> "Invalid
   call. Nonexistent function 'show_victory'" debugger break, loop
   dead, screenshot INTERNAL_ERROR. Recovery: stop, re-patch via MCP,
   verify `script_manage(read).content` tail AND `tail | cat -A` on
   disk before committing. Rule: after any patch, re-verify the file
   on disk at the end of the increment, not just right after patch.
 - `game_manage op="next_frame"` now rejects bare calls: "INVALID_
   PARAMS: next_frame requires a suspended game — call suspend first"
   (older notes said it takes no params). When the loop is live, no
   settle is needed at all: time advances naturally between MCP calls
   (`_end_t` read 2.5 -> 2.366 proved frames ticking). Avoid `input_
   sequence` settle when the loop is fine — a 30 s INTERNAL_ERROR
   timeout can mask that the loop already died; re-read debug_status
   rather than trusting a timed-out command.
 - Verified live (2026-11-19, gate_win=0 gate_player=0): fresh run;
   teleport (0,1.2,-116.5) into WinTrigger -> readback ["VICTORY",
   2.366, true, "LIVES 5", "(0.0, 0.9, -116.5)"]: WinTrigger._won==
   true (Area3D overlap fired on first physics frame), EndLabel "VICTORY",
   player capsule settled on alcove floor; 1152x648 stale=false
   screenshot reviewed: large GOLD "VICTORY" over the fading dark rect,
   two wall torches (rusty bases + gold flames) on the north wall, block-
   relief stone, flagstone floor, "LIVES 5" bottom-left; logs clean.

### Godot 4.7 / gotchas (learned on 2026-11-19, M10 3/3: full-campaign verification)

 - Full-campaign kill-clear, ONE fresh run: rounds of {kill-all eval +
   settle_frames + director poll}. kill-all: iterate
   `current_scene.get_children()`, skip `== Player`, `n is CharacterBody3D`
   then duck-typed `e.take_damage(999.0)` via a Variant holder. Two chains
   (240- then 360-frame settles): 17 + 39 = **56 kills = exactly the whole
   enemy table** 4 rooms x [2,2,3,3,4]. Chain polls
   `[[wave,state] x4] + [gate==null x4]`: WD1 hit [5,3] and freed
   GateNorth at round 9; each next director activated on its `wait_gate`
   drop-out; final poll at chain-2 round 16: `[[5,3],[5,3],[5,3],[5,3]]`
   + `[true,true,true,true]` — `GateSanctNorth` (win gate) freed
   automatically after wave 5, M10 added no campaign code.
 - Negative control + legitimate walk: walk eval BEFORE the campaign
   finished, `move_forward` pressed@f1/released@f110 + settle 130 stopped
   at z=-111.22 (closed gate: half-thickness + capsule radius) -> the
   gate physically guards the win area. After all gates freed: same
   teleport (0,1.2,-104) + _yaw=0 + input_sequence walked to z=-116.72
   THROUGH the gate line into the alcove, and
   `WinTrigger._won == true` read back: the Area3D fired by WALK-IN
   overlap, not by teleporting into the trigger.
 - Overlay-vs-eval timing trap: EndLabel was read "" after the 130-frame
   walk settle — the trigger fires ~frame 64 and the 2.5 s fade had
   already lapsed by the time the read ran (text clears at `_end_t <= 0`).
   `_won` + walk pos still prove the fire; to capture the VICTORY
   overlay at the walk position, re-called `pl.show_victory()` directly
   (trigger fire already proven this run) and screenshotted inside the
   fresh 2.5 s window: 1152x648 stale=false shows gold VICTORY over the
   fading rect in the torch-lit alcove, "LIVES 5" bottom-left.
   Rule: read `EndLabel.text` + `_end_t` in the SAME eval as the action;
   a long settle before reading races the fade away.
 - Checkpoint-ladder rungs death-proven (same run): Armory tp z=-30 ->
   `_cp` "(0,0,-23.8)", kill -> "YOU DIED", respawn (0,0.96,-23.8),
   lives 5->4; Catacombs tp z=-62 -> `_cp` "(0,0,-54.8)", kill -> "YOU
   DIED", respawn (0,0.96,-54.8), 4->3. During chain-2's ~96 s of
   settling the player (respawned INSIDE Catacombs at cp) took
   enemy hits to lives 0 -> GAME OVER reset lives=5/cp=(0,0,13) —
   expected reset, and the director chain completed REGARDLESS:
   wave-clear is independent of player survival (decoupling proven).
   Log `recent_errors []` throughout.
 - Teleport floor-snap variance (harmless): teleport y=1.2 reads
   0.0009 (snap while standing) whereas `_respawn()` (cp+1.2, gravity
   next frame) settles at 0.96. Both fine; don't chase it.
 - Mouse-look feel bug fixed (sky/floor slam on any flick, too-strong SENS):
   old source was `Input.get_last_mouse_velocity()` — a SMOOTHED velocity HINT
   (4.7.2 has velocity hints only, and NO `mouse_get_delta`: verified via
   `strings -a /usr/bin/godot` + api get_class); captured edge-warp spikes made
   md.y slam pitch to its ±1.45 rad clamp. Fix: `_input(eevent: InputEvent)`
   accumulates `(eevent as InputEventMouseMotion).relative` (class member list
   HAS `relative`, but a bare `eevent.relative` on the base type trips the
   analyzer: "cannot infer type"), `_process` consumes `_md` behind a 150 px/frame
   warp guard (`length_squared() >= 22500.0` -> skip) and clears it; SENS
   0.0030 -> 0.0022. LIVE synthetic proof: `pl._input(InputEventMouseMotion.new())`
   with relative (60,0) -> yaw exactly -0.132 (=60*0.0022), pitch untouched,
   `_md` cleared after settle; relative (0,80) -> pitch moved NEGATIVE (down-look,
   correct sign; the read also carried ~-0.04 rad of genuine user-mouse motion
   during the settle, since real MOUSE_MOTION events flow to our loop too); the
   huge injected (600,-400) left `_md` at (0,0) right after the call (guard
   rejected it). 1152 game screenshot: horizon level, far from clamp.
 - Debugger-break traps that FREEZE the MCP loop (both recovered via
   project_manage(stop) + project_run): (a) game_eval referencing a nonexistent
   static method on a singleton — `Input.warp_mouse_position` does NOT exist on
   Input (name exists in binary, class unconfirmed) — the eval's parse error
   BREAKS the running game, and every later eval reports NOT_READY/break;
   (b) the once-"benign" `!is_inside_tree()` C++ print (setting
   `e.global_position` before `add_child` in wave_director `_spawn_one`) NOW
   counts as a debugger break at ~3.4 s into any launched run (MCP capture runs
   with debugger active) — the loop was just never observed past spawn time
   before. Committed fix: `add_child(e)` BEFORE setting `e.global_position`
   (wave_director.gd, gated clean, print gone).
 - Eval-probe rule (tightened): a COMPILE-failing game_eval is as dangerous as
   a runtime member typo — probe only members verified via get_class/binary.
 - HUD health readout (user-facing gap: top-left bars read as mana/cd, HP
   was internal-only). Added via MCP node_create to Hud: HpBg + HpFill
   ColorRects (bar 28..268 px, red fill over dark bg) and HealthLabel
   ("HP 100", font 16, right of bar). Chose ColorRect over ProgressBar to
   match the EndRect precedent — ProgressBar fill needs theme StyleBoxFlat
   SubResources which are awkward to author through MCP, while ColorRect
   offset math mirrors existing gd. player.gd: _update_hp_hud() per frame —
   label `"HP " + str(int(_hp))`, fill `offset_right = 28.0 + 240.0*(_hp/HP_MAX)`
   (HP_MAX=100). LIVE proof: eval set _hp=45; post-respawn settle read
   _hp 88 with label "HP 88" and offset_right 239.2 = 28+240*0.88 EXACT;
   1152 screenshot shows red bar at ~76 % + "HP 76" over mana/cd bars.
   Note: MCP node paths in the EDITED scene include the root name
   (/Player/Hud/X) — unlike game_eval runtime paths.
 - MCP bridge can silently disconnect: if the user closes the GUI editor,
   every godot-ai call throws PLUGIN_DISCONNECTED; relaunch
   `godot --path . --editor` (nohup, background) and wait ~8 s for the
   plugin to adopt the server before retrying.
 - Arrow keys ALREADY bound to move_left/right/forward/backward in
   project.godot (keycodes 4194319..4194322) — user movement reports
   need no input-map edit.
 - Enemy "generic block" look (user complaint): ghoul/cultist .tres HAD
   PBR textures but uv1_scale 0.3/0.5 with uv1_world_triplanar=true —
   one texture tile spans ~2-3.3 m while bodies are 0.8-1.5 m → the
   pattern is larger than the creature = flat tint. Also normal_enabled
   was FALSE in the .tres despite normal_texture set (bumps inert).
   Fix via MCP material_manage set_param (persisted to disk, verified by
   grep): uv1_scale 2.2 (ghoul) / 2.0 (cultist) local triplanar
   (uv1_world_triplanar=false so pattern follows the body while
   walking), normal_enabled=true, tints ghoul olive-slime
   Color(0.48,0.55,0.42,1) over rusty_metal, cultist wine
   Color(0.5,0.24,0.2,1) over brown_leather. LIVE proof: enemies
   tp'ed 2.6 m and 6.0 m in front, 1152 screenshots show mottled
   organic detail + glowing eyes (no gd touched, headless gate N/A;
   editor load + run = validation). Wave 1 spawns ghoul×2 — identical
   pair in proof is the SPAWN_TABLE, not a material mix-up.
   Bonus: the "floating orange rounded rect" in earlier screenshots is
   the lit rusty iron gate in view (env), NOT EndRect (which is a
   full-screen veil whose gd only tweens color alpha).

### Godot 4.7 / MCP gotchas (learned on 2026-12-11, post-M10: crosshair)
  - Original Hud/Crosshair was an 8x8 ColorRect pixel-pinned at offsets
    (572,320)-(580,328): centered ONLY at 1152x648, drifted off the aim
    point at any other window size. Fix = all four anchors 0.5 + symmetric
    offsets: Crosshair became a 2x16 vertical bar (-1,-8,1,8) and new
    sibling CrosshairH a 16x2 horizontal bar (-8,-1,8,1), both
    Color(0.95,0.95,0.95,0.85) → resolution-independent "+" cross.
    LIVE proof: 1152 game screenshot shows white "+" dead-center over
    the corridor (no gd touched, headless gate N/A; editor save + run =
    validation).
  - Setting the four anchor_* props individually via node_set_property
    makes Godot derive and persist `anchors_preset = 8` on scene_save —
    harmless; the .tscn diff stays minimal and round-trips clean.
  - Code-mode `execute` has NO setTimeout/sleep (ReferenceError): to let
    a game run warm up, use separate tool calls or read project_run's
    game_status.ready / elapsed_msec — never sleep inside execute.

### Godot 4.7 / MCP gotchas (learned on 2026-12-11, post-M10: enemy polish batch)
  - Enemy-vs-structure collision re-verified LIVE after a user pass-through
    report: ghoul stopped at z=-15.72 against the CLOSED GateNorth
    (is_on_wall true, velocity zeroed) and, in the prior run, 1.15 m short
    of Pillar1 (is_on_wall true). Project-wide grep: ZERO
    collision_layer/collision_mask overrides — walls/pillars/gates are all
    StaticBody3D on default layer 1/mask 1, so the mechanism is uniform.
    A perimeter wall can't be "passed through" by a chaser at all: the
    player can never stand outside one, so the ghoul never paths into it.
    Cultist bolts still ignore geometry BY DESIGN (M6 distance-based hit
    test) — if a "pass-through" report is really about bolts, that is the
    bolt, not the enemy body.
  - UndoRedo rollback BIT AGAIN (3rd occurrence, script level): the four
    script_patch writes to player.gd landed ok, then the undoable scene
    ops (node_create/node_set_property/scene_save for Hud/BuffLabel) in the
    SAME increment silently reverted player.gd on disk — `git diff --stat`
    listed every other touched file but NOT player.gd (grep markers = 0,
    tail ended at `_input`). fx.gd/pickup.gd (untracked) survived. Rule
    re-confirmed: after ANY undoable node/scene op following script patches,
    re-verify every patched file on disk (grep + tail) before running or
    committing; re-apply lost patches via script_patch and re-gate.
  - game_eval code must be PURE GDScript: no `;` statement separators and
    no `{}` blocks (JS habits) — either is a parse error that BREAKS the
    live game (EVAL_COMPILE_ERROR + loop stall; recovery = project_manage
    stop + project_run). Indentation-based blocks only, one statement per
    line.
  - New HUD node: `Hud/BuffLabel` (Label, offsets 28/30..380/55, modulate
    orange (1,0.62,0.15), font 16 via theme_override) added under /Player/Hud
    via MCP node_create + node_set_property + scene_save; player.gd fetches
    it in the same lazy `_process` block as HealthLabel.
  - Verified live (gate=0 on all 9 touched .gd): spawn burst (GPUParticles3D
    child present + scale-in lerped 0.35→1.0, `_spawn_t` read 0.35); death
    cycle (`_dying` true, CollisionShape3D disabled, full 1.5 s
    fall/hold/sink then freed; green debris particles visible in a 1152
    screenshot); health pickup (Area3D spawn at player → body_entered →
    `_hp` 50→80 EXACT, pickup freed); boost (`_dmg_mult` 2.0 / `_dmg_t` 10,
    "DMG x2 2.0" label in screenshot); ember dart under buff 9999→9931
    (−68 = 34×2). Random drop ROLLS (22% health / 16% boost) are
    code-verified only — neither roll fired in the two test kills, so the
    pickup path was proven via direct `Pickup.spawn` eval instead.
  - Known-benign cultist cast noise shifted lines after the +59-line enemy
    patch: `cultist.gd:82/84 !is_inside_tree()/look_at` = old 63/65. Not a
    regression; loop stayed live through 57 such prints.

## Verification gates (use these after every change)

GDScript lint/type check, works with or without the editor open:

    godot --path ~/Projects/project-chimichanga --headless --check-only --script <file>.gd
    # exit 0 = clean; exit 1 + SCRIPT ERROR = fix it. Never claim a script works unrun.

Scene/resource validity comes from the editor through MCP (`scene_save`,
`scene_get_hierarchy`, `editor_state`). After any MCP edit, screenshot the
viewport and actually look at the image before continuing.

Never hand-write `.tscn`/`.tres` while the GUI editor owns them — drive them
through MCP tools so UID/import bookkeeping stays consistent.

## Repo conventions

- `.gitignore` (engine-generated): `.godot/`, `*.cache`, `.DS_Store`. Never
  commit `.godot/`.
- Commit after each milestone/increment, imperative one-line subject
  (`Add player controller`, `Greybox level: add ramps`).
- `addons/godot_ai/` is committed: it is a dev tool, inert unless a node calls
  it, and strip it from export presets before shipping (`--exclude` in an
  export preset or delete the folder in a release build).
