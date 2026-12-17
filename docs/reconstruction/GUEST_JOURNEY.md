# Yumori — Purposeful Guest Journey & Service Lifecycle (`GUEST_JOURNEY.md`)

## 1. Architecture Overview
Guest gameplay runs on ONE unified AI stack without competing state machines:
1. **`AnimalStateMachine3D`** (`scripts/living_artwork/animal_state_machine_3d.gd`) — 8 core states (`ARRIVING`, `IDLE`, `WANDERING`, `MOVING_TO_TARGET`, `WAITING`, `INTERACTING`, `RELAXING`, `LEAVING`) preserving `previous_state_elapsed_sec` before timer reset.
2. **`AnimalBehaviorController3D`** (`scripts/living_artwork/animal_behavior_controller_3d.gd`) — Owns `NavigationAgent3D`, neighbor separation, facing hysteresis, stuck recovery, single-elevation bridge height sampling, and emits `service_interaction_completed(guest_id, point_id)` BEFORE transitioning back to `IDLE`.
3. **`MasterResortDirector3D`** (`scripts/master_world/master_resort_director_3d.gd`) — Plugs into `ctrl.journey_planner` to guide every guest through a purposeful Japanese Onsen Resort visit and enforces the strict service lifecycle `AVAILABLE -> RESERVED -> SERVING -> COMPLETED -> AVAILABLE`.

---

## 2. Purposeful Guest Journey Flow
Every newly arriving guest enters at `Entrance_SouthGate` (`entrance_main`) and progresses through staged journey goals:

```mermaid
flowchart LR
    A["ARRIVAL (South Gate)"] --> B["NEED_TICKET"]
    B -->|"Counter free"| C["Reception Booth (Bear Clerk)"]
    B -->|"Counter busy"| Q["Reception Queue (Single File)"]
    Q -->|"ready_for_next_guest"| C
    C -->|"+10 Coins"| D["NEED_CHANGING (Changing Terrace)"]
    D --> E["NEED_ONSEN (Main Onsen Pool)"]
    E -->|"Walk in -> Submerge + Ripples + Bath Anim"| F["Onsen Completed (+25 Coins)"]
    F --> G["NEED_DINING_OR_SERVICE"]
    G --> H["Tea House (Cat) / Food Stall (Shiba) / Souvenir / Wellness"]
    H -->|"+15..80 Coins"| I["NEED_RELAXATION"]
    I --> J["Koi Pond / Sakura Picnic / Waterfall / Zen Garden"]
    J --> K["READY_TO_DEPART (South Gate Exit)"]
```

Initial resort guests spawned at boot are staggered across `NEED_TICKET`, `NEED_ONSEN`, `NEED_DINING_OR_SERVICE`, and `NEED_RELAXATION` so the resort feels naturally alive within the very first seconds of opening the game.

---

## 3. Root Causes Fixed During Reconstruction

| Bug Found in Audit | Root Cause | Fix Implemented |
|---|---|---|
| **Main Onsen earned 0 Coins in natural gameplay** | `AnimalStateMachine3D.transition_to(IDLE)` zeroed `state_elapsed_sec` before emitting `behavior_state_changed`, so `MasterResortDirector3D` always saw `0.0 < required_duration` and cancelled instead of paying. | Added `service_interaction_completed(guest_id, point_id)` emitted inside `AnimalBehaviorController3D` prior to transitioning to `IDLE`; `MasterResortDirector3D._on_controller_interaction_completed()` pays and exits bath cleanly once per `visit_id`. |
| **Guests rarely reached Reception / Tea / Food counters** | `MasterOnsenWorld` carved `1.55m` + `0.50m agent_radius = 2.05m`, swallowing `ReceptionBooth3D.service_point` (`1.65m`) and `DiningStall3D.order_point` (`1.85m`), causing `is_target_reachable()` to abort into `WANDERING`. | Reduced booth/stall carve radii to `1.15m`/`1.20m` and set approach points to `1.95m`/`2.05m` (`+0.30m..+0.35m` walkable margin). |
| **Queued Reception guests stalled behind counter** | `_advance_next_queued_reception_guest()` fired on `ticket_issued` (`t = 1.60s`) while `ReceptionBooth3D.busy` remained `true` until `t = 2.50s`. | Added `ReceptionBooth3D.ready_for_next_guest` emitted at `t = 2.50s` when `busy` clears, pulling the front queued guest immediately to the counter. |
| **Bathers played `bath` animation on dry stone steps** | `AnimalBehaviorController3D._enter_state(INTERACTING)` played `preferred_animation` AFTER emitting `behavior_state_changed`, overwriting `MainOnsenPool3D`'s step-in `"walk"` animation. | Moved `_play_animal_anim()` before `fsm.transition_to()` in `AnimalBehaviorController3D`, and made `MainOnsenPool3D.enter_bath()` switch to `"bath"` + waterline + ripples + collar only once settled inside the water. |
| **Guests stood in front of Tea/Food counter while eating** | Dining stalls left guests at `OrderPoint` or played `"eat"` before food was cooked. | Set `order_point.preferred_animation = "idle"` during cooking, smoothly tween guest to `SeatPoint` upon `dish_ready`, then play `"eat"`/`"sit"` beside the visible cup/ramen bowl + rising radial steam. |

---

## 4. Active Building & Staff Flows
- **Reception Booth (`ReceptionBooth3D`)**: Single-file isometric `queue_reception` (`InterestPoint3D` linear queue spacing) → `service_reception` → Bear Clerk cycles `0 (Idle) -> 1 (Greet) -> 2 (Prepare Ticket) -> 3 (Hand Ticket)` → `ticket_issued` pays base `10 Coins` (scaled by level/staff) → `ready_for_next_guest` advances queue.
- **Main Onsen Pool (`MainOnsenPool3D`)**: Respects `BuildingManager` `get_effective_capacity()` (`4 -> 8` physical seats, zero overlap). Guests walk smoothly into their assigned `Seat_1..8`, play their official species `bath` sprite animation (zero species morphing), sit at `y = -0.30` beneath the opaque `PoolWaterSurface` (`y = 0.08`) so hardware Z-buffer creates a crisp horizontal waterline, hide ground contact shadows, gain a bubbly foam water collar + animated concentric ripple ring + rising hot-spring steam + foreground stone rim occlusion.
- **Tea House (`TeaHouse3D`) & Food Stall (`FoodStall3D`)**: `FREE -> RESERVED -> COOKING (10-step Cat Tea Master / Shiba Chef animation frames) -> SERVED (cup/bowl appears on table + soft radial steam rises, guest walks to `SeatPoint` cushion/stool) -> DINING (guest plays `eat`/`sit`) -> finished (+15 / +30 base Coins) -> FREE`.
- **Expansion Stations (`ExpansionStation3D`)**: `SouvenirShop_SW` (Tanuki), `PrivateBath_NW` (Capybara pose gated strictly to `capybara`), `MassageInterior_East` (Panda + Shiba pose gated strictly to `shiba`), `InnInterior_East` (Rabbit + Bear sleeping pose gated strictly to `bear`), `Watermill_NW` (Otter + continuous spinning `Axle/Wheel`), `Picnic_West`. Non-matching species keep their own official sprites.

---

## 5. Edge-Case Protection & Observable Gameplay Feedback
- **Deduplicated Revenue**: Every visit creates a unique `visit_id` (`guest_id#vN`) tracked by `EconomyManager`; cancellations, early departures, or timeouts (`20s` dining timeout) free the station with `0 Coins` awarded.
- **Locked / Upgrading / Full Handling**: `MasterOnsenWorld._sync_interest_point_locks()` disables locked zones/upgrading buildings on `InterestPoint3D`; `MasterResortDirector3D` routes guests past full/locked stations with bounded queue retries (`max 2`) so guests never stall indefinitely.
- **Diegetic Feedback**: Subtle floating status icons (`ui_quest`, `ui_water`, `ui_shop`, `ui_heart`) via `HybridAnimal3D.show_status_badge()` and `+N Coins` floating `Label3D` popups upon genuine `EconomyManager.service_revenue_earned` signals.
