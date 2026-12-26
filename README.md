# Dice Roll

A 3D dice-tossing game in Godot 4.7 with a progression loop: **throw dice → score points → earn coins → buy better dice → choose which six to bring next round.**

A round: six dice sit in the strip at the bottom of the screen. Click and drag from a slot to throw the die into the arena, where it bounces, tumbles, and scores off whatever face ends up pointing up. Dice that land in the arena stay there and physically collide with each other. You can pick a landed die up and throw it again — but re-throws are limited, and which dice get one is your call.

## Running

Open the project in Godot 4.7+ (Jolt Physics, Forward+ renderer) and press **F5**. The main menu loads first; press **PLAY** (or Space / Enter) to enter the shop, then **START ROUND** to play.

### Tests

```
godot --headless res://tests/test_economy.tscn
```

289 assertions across the stat layer, the run state, the arena's scoring, the hands and the shop. Exits non-zero on failure.

## Controls

| Action | Input |
|---|---|
| Pick up a die from an inventory slot and toss it into the arena | Left-click + drag from a slot |
| Pick up and re-toss a die already in the arena (costs one of the round's re-throws) | Left-click + drag on the die |
| Cancel a throw mid-drag (arena: die returns to rest pose, inventory: slot is refunded, die disappears). Once the left mouse is released, the throw is committed — right-click does nothing post-release | Right-click |
| End the round, get paid, and go to the shop | **R**, or the **END ROUND** button |
| Roll in place (debug alternate, random rotation — doesn't score) | **Space** |

### Main Menu

| Action | Input |
|---|---|
| Start the game | **PLAY** button, **Space**, or **Enter** |
| Open the options | **OPTIONS** button |
| Quit | **QUIT** button |

## The Loop

This is the part that makes it a game rather than a toy.

**A round.** Each round has a **target**, set by the blind you are up against. A run is four levels of three blinds each (Small, Big, Boss), and the targets climb from 90 in the Rookie Table to 410 at THE HOUSE. Throw your dice until you hit the target, then end the round.

**The dice make a hand, and the hand is what multiplies.** The faces showing on the table are read as a poker hand: a pair, two pair, a full house, six of a kind. That hand's multiplier (x2 for a pair up to x12 for six of a kind) multiplies the round's score, so a table of six low dice can beat a table of one good die if the faces line up. The hand is made of the faces the dice are **showing**, so a re-throw can change it — and the score only ever goes up, so breaking a hand never costs you points. Chasing a hand is therefore always safe, and the round's real decision becomes *which die* deserves one of your three re-throws.

**Re-throws are a shared budget.** Each die gets two landings: the throw from the strip, plus one re-throw of the die once it's sitting in the arena. But re-throws come from a **shared budget of 3 for the whole round** — so you can't re-throw all six dice, you have to pick which ones deserve a second chance. That's the round's one real decision.

**A die keeps its best landing.** Re-throwing can only improve a die, never make it worse, so hunting for a better face is free of risk. The cost is the re-throw itself.

**Dice can't be farmed.** A die that has used both its landings is locked — pick it up and it won't score again. Without that cap, a die in the arena could be thrown forever and the coin economy would mean nothing.

**Getting paid.** Hit the target and you advance to the next round and collect the blind's reward plus a fiftieth of your score — Balatro's blind reward is a flat $3/$4/$5 depending on the KIND of blind, and a fiftieth of a point is a coin. So the first blind pays `3 + score ÷ 50`, and a boss blind pays `5 + score ÷ 50`. The divisor is 50 rather than 10 because hands multiplied the score by about six: a fiftieth keeps a blind's income at roughly one die, which is what the shop was priced for. Miss it and you keep the points you scored but stay on the same round — the shop is still open, so you can buy a better die and try again.

**The economy is Balatro's.** A fresh run starts with **0 coins**, and the shop is priced against that: dice cost **$3 to $10**, the same at every level of the run (Balatro never reprices an item as the run deepens — what changes is what you can afford). One blind's income buys roughly one die: the cheap one twice over, the $10 one if you saved for it. The reward does NOT grow with depth — what grows is your SCORE, because the targets are higher, so a deeper blind pays more the better you play it. Miss a blind and it pays nothing, so a blind you can't beat can never be farmed.

**The shop is a window, not a list.** Coins buy dice. Each die costs more than the last copy of itself (1×, 1.5×, 2× the base price), so stacking one flavour is a luxury. The FOR SALE column shows a **shelf of four** dice drawn from the level's stock, and a **REROLL** turns to a different shelf (3 coins, then 5, then 7…). That is what makes finding a die a hunt you pay for rather than a list you read. Dice you already own stay buyable from your collection, so you can still top up a build — the shelf is for finding something NEW.

**Vouchers** are one-time buys for the whole run: **EXTRA THROW** (two more shared re-throws every round), **SIDE BET** (every die gets another landing), **HAND LOVER** (every hand is worth one more multiplier) and **DEEP POCKETS** (every reroll costs 2 fewer coins). Balatro's vouchers are the same idea — a short list of rules that change the rest of the run.

**Some blinds want a hand, not just a number.** THE HOUSE pays out only if the dice make a three of a kind or better, and some blinds add +1 to every hand's multiplier — so a blind can make a specific hand the thing you build towards.

**The loadout is the actual strategy.** You own whatever you've bought; you bring exactly six. Owning a great die is worthless if you can't bring it, so the loadout screen is where the real choice happens — and your dice's expected value is shown right there so you can compare.

**Refined hands** (one-off, 12 coins) buys every round one extra re-throw. EXTRA THROW (15 coins) is the voucher version and gives two.

## Goal

Score points by rolling the dice. Reach the round's target and a "Target reached!" message fades in at the center of the screen. End the round whenever you want — hitting the target is what advances you.

## Main Menu

The menu is a **3D room with the game's own dice falling through it**. `main_menu.tscn` is a `Node3D`: a camera, two directional lights, a felt wall at the back, and the rain — the real dice mesh, dressed in the real variant materials, tumbling down in front of the wall and recycling when they leave the frame. The interface sits over the top of it in a `CanvasLayer`.

**The title is drawn, not typed.** `tools/make_title_art.py` renders "DICE ROLL" as a wordmark — gold gradient letters, a heavy ink outline, a dark extrusion and a top bevel — and a soft gold halo behind it breathes slowly. The OPTIONS screen gets the same treatment with its own wordmark.

**The buttons react.** Hovering a menu button springs it up a few percent, lights a gold outline behind it and sends a shine sweeping diagonally across its face; pressing it squashes and clicks. See `menu_button.gd`.

**No dead space.** The old menu had an empty gold frame waiting for art that never arrived, which read as something broken. That frame now holds **YOUR DICE** — the six dice in the player's current loadout, in their own icon art — so the middle of the screen shows something the player actually wants to look at, and it changes as the run goes on.

Space / Enter also starts the game from the menu. The whole layout is built programmatically in `main_menu.gd._ready()` — same pattern as the in-game HUD — so it's easy to iterate on while the design is in flux.

## The Shop

The shop is **one screen**. It used to be a single tall column inside a scroll view — 1527 pixels of content in a 648 pixel window — so half of it was below the fold and buying a die meant scrolling down to its price. A shop is a place you *compare* things, so the whole comparison now fits on the page.

The layout follows Balatro's own shop, band by band:

| band | what it holds |
|---|---|
| **Header** | the drawn "SHOP" wordmark, the coins, the blind you are up against **and its rule**, and what happened last round |
| **Top band** | three columns — what is **FOR SALE**, what you **OWN**, and the **UPGRADES** and **VOUCHERS** you can buy |
| **Hand band** | the six dice you are bringing, as big cards — the shop's real decision, so it gets the biggest cards on the screen |
| **Ladder** | every hand of dice and what it is worth, as one row of chips |
| **Actions** | your expected score against the target, as an animated bar, then **PLAY** |

Nothing scrolls. The only list that can overflow is YOUR DICE, and it scrolls inside its own panel rather than moving the rest of the shop.

**The wordmark is drawn, not typed.** `tools/make_title_art.py` renders "SHOP" the same way it renders the menu's title, with a gold halo breathing behind it.

**Everything reacts.** Buttons spring up, light a gold outline behind themselves and send a shine sweeping across their face; the die cards lift and grow a halo in the die's own colour; the coin counter pops and floats the difference away from itself when the money changes; the score bar slides to its new value instead of jumping. The shared treatment lives in `reactive_button.gd` and `reactive_card.gd` — the menu's buttons and the shop's thirty-odd buttons are the same code, so the two screens feel like one game.

**The blind's rule is the most important line.** It decides which dice are worth buying, so the player has to know what is coming before they spend. It sits in the header, next to the blind's badge, coloured by the kind of blind it is.

## The Arena (the level itself)

The arena is the screen the player looks at longest, so it got the same treatment as the menu and the shop.

**The room is dark, and the table is the light.** The old arena was a pale grey box: the walls were light grey (`a7acb7`) and the backdrop gradient ran *brightest at the top*, so the whole upper half of the screen was a flat grey field with nothing in it. Now the room's light is **baked into the wall texture** — near-black at the ceiling, a warm dim wash behind the table — so the walls read as a room rather than as a background, and the lit cloth is the brightest thing on screen by a mile. `tools/make_wall_art.py` makes it: the same seamless felt weave as the menu's wall, multiplied by the gradient.

**The room has a name on the wall.** A gold plaque carrying the level's name — ROOKIE TABLE, THE SHARP ROOM, IRON VAULT, THE DIAMOND TABLE — hangs on the back wall. It is a `Label3D`, so it is real 3D text in the room, foreshortened with the wall, and it breathes very slightly. The text is **measured with the font's own metrics** and scaled to fit the wall, so a long name never overflows its plaque.

**The HUD leads with the hand, not the score.** The score is just dice; the hand is what those dice are *worth*, and it is the thing the player is chasing. So the top-left plate leads with the hand and its multiplier, and the score sits under it in a **bar against the target** that slides to its new value instead of jumping — the fastest read on the screen. The target number moved into that bar, which freed the top-right panel to be about the one thing the HUD cannot show anywhere else: **the blind's rule**.

**The controls shrank to nothing.** A seven-line legend was eating a quarter of the screen to explain four things a player reads once. It is now three small lines tucked under the score plate.

**The six dice are cards now.** The inventory strip was a row of small buttons; it is six cards with the die's own icon over its name, and they carry the same reactive treatment as everything else — hovering springs the card up, lights a halo in the die's own colour and sweeps a shine across the face.

**The shells are collision and nothing else.** A `CSGShape3D` does not take a `material_override` from the shape — it draws its generated mesh with the default material — so the walls and the floor slab were lighting up as pale tan wedges either side of the table. They are now hidden (`visible = false`) and kept purely for collision; the visible room is the backdrop quads, the wall caps and a floor plane.

## Dice Variants

Dice come in **appearance variants**. A variant changes only how a die looks —
the mesh, collision shape, face count and face values are identical across
every variant. Variants are declared in `dice_variants.gd` and assigned to
inventory slots via `world.gd`'s `inventory_variants` array (editable in the
inspector, so the lineup can be rearranged without touching code).

Current roster:

| id | Look | Notes |
|---|---|---|
| `classic` | The original grey die | Matches the source GLB's material exactly — the fallback for any unknown id |
| `bone` | Warm off-white | Default slot 1 |
| `obsidian` | Near-black, glossy | Metallic pips |
| `gold` | Metallic gold | Needs a sky/environment to reflect — looks near-black without one |
| `crimson` | Deep red, cream pips | |
| `glass` | Translucent | Alpha transparency, double-sided |
| `ember` | Charcoal with glowing pips | Emissive pip material |
| `marble` | Mottled stone | Procedural `NoiseTexture2D` body — no external art file |

### How variants work without Blender

The imported `DiceTest1.glb` mesh has **two surfaces**:
- surface 0 = `"Dice"` — the body
- surface 1 = `"Hole"` — the recessed pip cavities

Because the pips are their own surface, the body and the pips can be dressed
**independently** — gold body with black pips, charcoal body with glowing
pips, and so on. `die.gd` applies the variant via `set_surface_override_material()`
per surface (not `material_override`, which would paint every surface the same
color and erase the pips).

The mesh also has UVs laid out as a clean 4×4 atlas with one cell per face,
so a single texture can dress each face separately — that's what the marble
variant's noise texture uses.

Adding a variant = adding one entry to `SPECS` in `dice_variants.gd`. No
other file needs to know about it.

## Stat Layer

Every variant also carries a **stat** — the mechanical reason to pick that
die over another one. A stat never changes the die itself; it changes what
the die is *worth* when it settles. The face is still read off the mesh
exactly as before, then the stat converts that face into a score.

Stats live in `dice_stats.gd`. Each entry has a short `stat_name` (shown
under the inventory slot), a `stat_text` (shown in the slot tooltip), and a
`rules` dict.

### Scoring order

Fixed, so the player can learn it:

1. start from the face value
2. add the `flat` bonus (applies to every roll)
3. add `face_bonus` for the face that landed
4. add `face_penalty` for the face that landed (stored negative)
5. clamp at zero — **a die never scores negative**

### Roster

| id | Stat | Effect | Faces 1–6 score |
|---|---|---|---|
| `classic` | Plain | No tricks | 1, 2, 3, 4, 5, 6 |
| `bone` | Cushion | 1s and 2s count one extra | 2, 3, 3, 4, 5, 6 |
| `obsidian` | Edge | +1 to every roll, but a 1 gains nothing | 1, 3, 4, 5, 6, 7 |
| `gold` | Jackpot | A 6 counts as 10 | 1, 2, 3, 4, 5, **10** |
| `crimson` | Bloodletter | A 6 counts as 12, but a 1 is worth nothing | 0, 2, 3, 4, 5, **12** |
| `glass` | Brittle | +2 to every roll, but a 1 shatters to nothing | 0, 4, 5, 6, 7, 8 |
| `ember` | Kindling | A 6 scores and the die rolls again (up to 3 extra rolls) | 1–6, plus chain |
| `marble` | Steady | +1 to every roll, +2 more on 4s and 5s | 2, 3, 4, 6, 7, 7 |

### Exploding dice

`ember` uses the one rule that isn't pure arithmetic: `explode_on: 6`. When
the die lands on its explode face it scores, then **tumbles again** and the
chain continues — up to `DiceStats.MAX_EXPLOSIONS` (3) extra rolls. The whole
chain reports as a **single** `roll_finished` event carrying the accumulated
score, so the world scores it once and the player hears one chime.

The chain is tracked in `die.gd` (`_chain_score`, `_chain_faces`,
`_chain_notes`) and reset at the start of every fresh toss, so a previous
chain can never leak into the next throw. Grabbing a die mid-chain
finalizes it and banks the points already earned.

### Signal

```gdscript
signal roll_finished(score: int, faces: Array[int], notes: Array[String])
```

- `score` — points the roll is worth **after** the stat is applied
- `faces` — the raw face(s) that landed, in order (one entry normally,
  several for an explosion chain)
- `notes` — human-readable explanation of what the stat did

`world.gd` renders the "Last roll" line from these:

```
Last roll: 4                      plain roll
Last roll: 6 → 10  [+4 for a 6]   a stat changed the value
Last roll: 6 → 6 → 6 = 18  [...]   an explosion chain
```

Unknown variant ids fall back to `classic` (no modifiers, no explosion), so
a typo can never crash the game or silently buff a die.

## Project Layout

```
project.godot       — Godot project config (main scene, physics, rendering)
main_menu.tscn      — main menu scene: 3D room (camera, lights, felt wall,
                      falling dice) + a CanvasLayer for the interface
main_menu.gd        — menu script: builds the wordmark, the status pill,
                      the YOUR DICE strip and the PLAY/OPTIONS/QUIT buttons
menu_button.gd      — menu button with the hover treatment: spring, glow,
                      shine sweep, click
menu_dice_rain.gd   — the falling dice behind the menu
menu_backdrop.gd    — the felt wall, resized to fit the window
World.tscn          — game scene: 3D world (floor + walls), camera, lighting, HUD
die.tscn            — die prefab: RigidBody3D + GLB model + box collision
die.gd              — die physics: drag-toss from arena OR inventory, face
                      detection via dot-product, roll_finished signal,
                      inventory_drag_canceled signal (right-click refund),
                      variant_id → applies appearance variant materials,
                      stat layer → resolves face into score + explosion chain
dice_variants.gd    — appearance variant registry (body + pip materials per
                      variant); the single place to add a new look
dice_stats.gd       — stat layer registry (scoring rules per variant) plus
                      the evaluate() function that turns a face into a score,
                      landing_distribution() (exact score distribution) and
                      best_of_expected_value() (expected score of the best
                      of N landings)
dice_shop.gd        — shop registry: what each die costs, and the price
                      escalation for extra copies
run_state.gd        — autoload "RunState": coins, owned dice, loadout,
                      round number, target, save/load to user://. The single
                      source of truth for progression
world.gd            — HUD, inventory strip (6 slots, one die each), audio
                      subsystem, round scoring (per-slot best landings), the
                      shared re-throw budget, end-of-round payout
shop.gd             — the between-rounds hub: round report, dice catalog,
                      collection, loadout editor, upgrades. Laid out to fit
                      on ONE screen (no page scroll)
reactive_button.gd  — the shared reactive button: hover pop, glow, shine
                      sweep, click. The menu's and the shop's buttons are
                      the same code
reactive_card.gd    — the shared reactive card: hover lift and a halo in
                      the card's own accent colour
arena_look.gd       — the arena's LOOK: procedural felt, gold rail, room
                      shell, lights, the level's sign on the back wall.
                      Visual only — the scene's CSG shells keep the
                      collision, so the dice land exactly where they did
arena_palette.gd    — the room's colours: one table hue per level (ante),
                      a darker shade of it per blind
arena_fx.gd         — the arena's JUICE: score popups, hand-name shouts,
                      gold sparks, confetti, camera shake, cloth flash
dice_hands.gd       — the HAND ladder: detects a poker hand from the faces
                      on the table and says what it is worth (x1 … x12)
tools/shot_arena.gd — screenshot tool: renders the arena (and a spread of
tools/shot_levels.gd dice) to /tmp for checking the look
tools/shot_shop.gd — screenshot tool: renders the shop and its hover
                      states to /tmp, and reports whether the whole shop
                      fits on one screen
tools/simulate_blinds.gd — balance simulator: plays a run through the game's
                      OWN scoring code and reports each blind's clear rate
tools/make_sfx.py    — the SFX generator (stdlib-only, deterministic WAVs)
tests/              — headless test suite (289 assertions)
sounds/             — synthesized SFX (swap-friendly WAVs):
                      select.wav (UI click), impact.wav (die contact thud),
                      score.wav (settle chime), hand_up.wav (a hand goes up),
                      fanfare.wav (blind cleared), fail.wav (missed),
                      coin.wav (bought something), ante.wav (new blind)
DiceTest1.glb       — die 3D model (imported)
icon.svg            — project icon
```

## How It Works

- **Inventory drag:** the bottom-center strip holds six slots, one die each, taken from the player's loadout. Each slot's button is labeled with its variant name and tinted with that variant's accent color, so the lineup is readable at a glance. Click and hold on a slot, drag across the arena to aim, and release to throw. Spawning uses the same cursor-projection math as an arena drag — the die appears at drag height (5.0) directly under your cursor on release-mouse-down, then tracks your cursor as you aim. The slot becomes empty ("used") on press; right-click while left is still held refunds the slot and the die disappears without scoring. Once left is released the throw is committed — whatever the die lands on is what you get. Release uses a dedicated toss-feel path — see the next bullet.
- **Variants:** the die spawned from a slot wears that slot's variant. The variant is set on the die *before* it enters the tree, so `die._ready()` has the materials in place for the first rendered frame. `variant_id` has a setter that re-applies the materials on change, so a live die can be re-dressed at runtime. An unknown variant id falls back to `classic` rather than erroring.
- **Stats:** the variant's stat converts the landed face into the score that's actually added to the total. The face on the die and the points it scores are now two different numbers — a gold die landing on a 6 shows `6 → 10`. The inventory strip shows each slot's stat name directly under the variant name, so the player can compare options before choosing which die to throw (and the tooltip carries the full rule).
- **Inventory toss feel:** inventory-spawned dice have `_grab_offset = Vector3.ZERO` because the cursor can't grab off-axis from a 2D button. That means `apply_impulse(impulse, offset)` produces zero torque (r × F = 0 × F = 0) and the die would just slide straight down. Instead, on release we set `linear_velocity = drag_velocity + upward lift` and spin around the axis perpendicular to drag in the XZ plane (the natural end-over-end tumble axis for a horizontal throw). Spin magnitude scales with drag speed and is capped so whip-fast throws don't go orbital. Drop-in-place (no real drag) still gets the lift + a default forward flip around +X so the die visibly tumbles. All deterministic — no randomness.
- **Arena drag-throw:** the die is frozen during drag and directly moved to follow the cursor on a horizontal plane at `drag_height`. The grab offset (cursor hit point − die center) is captured in 3D and used as the torque arm on release — `apply_impulse(impulse, grab_offset)` makes Godot compute both linear and angular momentum from the offset, so click near the top of the die → pitch/roll torque, click near an edge → bigger tumble.
- **Drop-in-place (arena):** if the cursor barely moved between grab and release (drag-end speed < `min_release_speed`, default 50 u/s), the toss falls back to a small downward impulse (`min_release_force`, default 5 N·s) applied at the grab point. A top-corner grab flips the die; a dead-center grab drops flat. Inventory throws don't hit this path — they have their own toss-feel handler above. Fully deterministic — no randomness.
- **Cross-die collision:** all dice share the default collision layer / mask (layer 1, mask 1), so dice that land in the arena physically bounce off each other on impact. No special collision setup required.
- **Bounce:** the die has a `physics_material_override` (bounce 0.3, friction 0.5) so impacts feel alive instead of landing dead. Tune in the inspector on `die.tscn`.
- **Score detection:** when the die settles (RigidBody3D `sleeping = true`), each face's local normal is rotated into world space via `global_transform.basis` and the one with the highest dot product to `Vector3.UP` is the top face. That face is then run through the variant's stat layer (`dice_stats.gd`) to get the score. See the Stat Layer section for the full scoring order and the explosion-chain rule.
- **Round scoring:** the score is the sum of each *slot's* best landing, not a running total of every throw. `die.gd` tracks its own landings (`_landing_scores`, `best_score`) and reports them; `world.gd` keeps `_slot_best` per slot and sums it. A worse re-throw therefore can't lower the score, and a die that has used both its landings is locked — `_record_landing` refuses it, so points can't be farmed by throwing one die forever.
- **Re-throw budget:** retries are a shared round-wide pool (`_retries_left`), not per-die. A die asks the world for one via the `retry_request` callable before it can be picked up, and hands it back via `retry_refund` if the throw is canceled with right-click. The die's own `max_landings` (2) is the second, independent cap.
- **Progression:** `run_state.gd` is an autoload (`RunState`) so coins, ownership, loadout and round number survive scene changes. It saves to `user://dice_roll_save.json` as JSON and repairs itself on load — a hand-edited or corrupt save can't produce an impossible loadout.
- **Shop:** `shop.gd` builds its whole UI in code (same pattern as `main_menu.gd`) and lays it out so the whole shop fits on one screen — the content is 1108x620 in a 1152x648 window, and `tools/shot_shop.gd` prints that measurement on every run so an overflow shows up in the log instead of only in a screenshot. Buying goes through `RunState.buy_die()`, which charges the escalating copy price and refuses if you can't afford it. The loadout editor adds and removes dice by id, bounded by what you own and by the six-slot limit. The hover treatment is shared with the menu: `reactive_button.gd` (pop, glow, shine) and `reactive_card.gd` (lift, accent halo).
- **HUD:** `CanvasLayer` with a `PanelContainer` (top-left score + last roll + per-die breakdown), a target panel (top-right, with coins and re-throws left), a controls legend, a centered `Label` for the target-reached message, an **END ROUND** button (bottom-right) and the inventory strip (bottom-center, six slot buttons). The win message tweens `modulate:a` from 0 → 1 → 0 over 4.4s when the score first crosses the target.
- **Audio:** three non-positional `AudioStreamPlayer`s (not `AudioStreamPlayer3D` — the camera is fixed, so spatialization doesn't add anything). Streams are loaded from `res://sounds/{select,impact,score}.wav` at runtime via `load()`, so a missing wav degrades to a no-op rather than crashing. Trigger points:
  - **select** — fires on `button_down` of any inventory slot. Sharp 1500 Hz click with a 6 ms exp decay.
  - **impact** — connected to each die's `body_entered` signal. Die.tscn sets `contact_monitor = true` + `max_contacts_reported = 4`. Low thud (120/250/80 Hz with brown-noise overlay) with a 70 ms exp decay. Globally throttled to one sound per 70 ms (`IMPACT_COOLDOWN_MS`) so a chaotic roll doesn't drown the score chime — two dice colliding at the same instant register as one impact (single physical event).
  - **score** — fires from `_on_die_rolled` (one chime per settled die). 880/1320/1760 Hz triad (A5 + E6 + A6) bell-like decay. Multiple dice settling in the same frame layer their chimes; the additive overlap sounds pleasing rather than clipping.
- **The room's look:** `arena_look.gd` builds the whole room in code — a procedurally generated felt texture (fibre noise over a blotchy mottle, a baked vignette, a painted double gold border and faint suit motifs), a raised gold rail, the walls (unlit quads carrying `art/ui/room_wall.png`, whose light is baked in: near-black at the ceiling, warm behind the table), a gold plaque on the back wall carrying the level's name, and the lights. The scene's CSG shells are **collision and nothing else** — they are hidden, because a `CSGShape3D` draws its generated mesh with the default material and ignored `material_override`, which lit the walls and the floor slab as pale tan wedges.
- **The table says where you are:** the cloth's colour comes from the run, not from the script. Each **level (ante)** has its own table colour — green, blue, red, purple — and each **blind** inside a level gets a darker shade of it, so a new blind is a darker table and a new level is a different colour entirely. `arena_palette.gd` holds the colours. The cloth's *value* never changes: the near-black dice only read against a cloth lighter than they are.
- **One room, one height:** the three walls of the room are all the same height (14 units, standing on the floor slab), so the arena reads as a box instead of a set of slabs at different heights.

## Tech

- **Godot 4.7** with Forward+ renderer
- **Jolt Physics 3D** for the rigid body
- **GDScript** for all gameplay code
