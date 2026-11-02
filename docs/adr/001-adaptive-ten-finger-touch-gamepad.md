# ADR-001: Adaptive Ten-Finger Touch Gamepad

**Status:** Proposed  
**Project:** Codex Micro Tablet  
**Platform:** Android tablet  
**Target:** PC gaming through the existing gamepad HID connection  
**Priority:** User experience, reliability, extensibility

---

## 1. Context

We are developing a touchscreen-based gamepad designed for an Android tablet placed flat on a desk.

Unlike conventional virtual gamepads, users will not hold the device or continuously look at its screen.

Instead, they will:

1. Place the tablet flat on a desk.
2. Rest both hands naturally on its touchscreen.
3. Allow the system to detect and calibrate their finger positions.
4. Lift, tap, hold, or drag individual fingers to control a game.
5. Keep their attention on the PC monitor rather than the tablet.

The primary challenge is not reproducing the visual appearance of a physical controller.

It is providing a comfortable, accurate, and reliable gaming experience without physical buttons or tactile boundaries.

### Design hypothesis

A user may operate a touchscreen gamepad without looking at it if:

- Controls are positioned around their natural finger locations.
- Each finger uses an interaction pattern suited to its capabilities.
- The system tolerates reasonable variations in touch position.
- Accidental activations and missed inputs are minimized.
- Controls remain predictable as the user's hands move.
- Calibration and recovery require minimal interruption.

We must validate this hypothesis through user testing rather than assume it is correct.

---

## 2. Decision

We will implement a **Finger-Adaptive Input System** composed of independent, reusable interaction patterns.

Finger identity, gesture interpretation, gamepad mapping, and HID output must remain separate concerns.

The system will support interchangeable interaction patterns such as:

- Tap
- Hold
- Drag
- Directional movement
- Analog joystick
- Modifier
- Gesture combinations

Each finger can be assigned an interaction pattern independently.

Changing a finger's interaction pattern must not require modifying the touch detection system or HID implementation.

The initial gamepad layout will be a configurable profile, not a hardcoded design.

**The primary product requirement is reliable eyes-free gaming, not maximizing the number of gestures or available controls.**

---

## 3. Goals

### 3.1 Primary UX goals

**Eyes-free interaction**

After initial setup, the user should be able to operate the controller while watching the game.

**Natural resting posture**

Users should be able to rest their hands comfortably on the tablet.

Resting fingers must not accidentally trigger gamepad actions.

**Reliable activation**

Users should be able to lift and return a finger near its calibrated position without needing precise visual targeting.

**Low cognitive load**

Input patterns should be intuitive and predictable.

Avoid requiring users to remember complex gesture combinations for frequent actions.

**Adaptability**

Different users may have different hand sizes, finger mobility, and preferred interaction patterns.

**Long-session comfort**

The design must consider fatigue, repetitive motion, and hand drift during extended gameplay.

### 3.2 Engineering goals

- Reusable gesture recognizers.
- Configurable finger-to-action mapping.
- Independent per-finger interaction state.
- Multi-touch support.
- Calibration and positional tolerance.
- Reliable HID press/release lifecycle.
- Automated testing of touch-to-HID behavior.
- Instrumentation for evaluating interaction quality.
- Minimal changes to the existing HID transport.

### 3.3 Non-goals

The first implementation will not attempt to:

- Build a visually realistic Xbox or PlayStation controller.
- Use machine learning to classify anatomical fingers.
- Guarantee support for every game and every button combination.
- Automatically change mappings during active gameplay.
- Implement complex gesture recognition using an LLM.
- Replace the existing HID transport.
- Implement camera-based hand, head, or eye tracking.

---

## 4. Initial Interaction Model

### 4.1 Resting and activation

A finger may initially rest on the touchscreen without producing a gamepad action.

After calibration:

1. The finger's resting position becomes an anchor.
2. The current resting touch is treated as neutral.
3. When the finger lifts, its assigned control becomes armed.
4. When the finger touches down again near its anchor, the assigned interaction pattern activates.
5. Subsequent movement, holding, or release is interpreted by that pattern.

For a Tap-to-Action control:

```text
Finger resting
      |
      | Calibration completed
      v
NEUTRAL
      |
      | Finger lifts
      v
ARMED
      |
      | Finger touches near anchor
      v
BUTTON DOWN
      |
      | Finger lifts
      v
BUTTON UP
      |
      v
ARMED
```

This distinction is essential:

**Initial finger contact is not a button press. A new valid touchdown after arming is.**

### 4.2 Resting does not imply continuous contact

Users are not required to keep all ten fingers touching the screen throughout gameplay.

The system remembers calibrated anchors when fingers are lifted.

A finger can remain lifted until its next action.

### 4.3 Tap semantics

Default Tap behavior:

- Valid touchdown: HID ButtonDown.
- Finger held down: button remains pressed.
- Finger lifted: HID ButtonUp.

This supports both tapping and holding.

A short tap must produce a valid press/release sequence without an artificial delay unless required for compatibility.

Double-tap and long-press gestures may be added later, but must not delay ordinary button activation by default.

---

## 5. Initial Finger Mapping

This is an experimental default profile.

It must remain editable.

| Finger | Initial interaction | Intended function |
|---|---|---|
| Left thumb | Touch + Drag | Left analog stick |
| Left index | Tap / Hold | LT |
| Left middle | Tap / Hold | LB |
| Left ring | Short directional drag | D-Pad / secondary action |
| Left pinky | Tap | Configurable button |
| Right thumb | Touch / Move / Drag | A/B/X/Y selection |
| Right index | Tap / Hold | RT |
| Right middle | Tap / Hold | RB |
| Right ring | Short directional drag | Secondary control / modifier |
| Right pinky | Tap | Configurable button |

The right thumb's four-button mapping requires experimentation.

Candidate patterns include:

- Four directional touch zones around an anchor.
- Touch followed by directional movement.
- Finger modifiers that change the selected button.

These must be implemented as interchangeable strategies.

The initial profile does not yet provide a satisfactory universal mapping for the right analog stick, L3/R3, Menu/View, or all simultaneous face-button combinations.

These are explicit design gaps, not features to silently assume are solved.

Profiles may provide different mappings for:

- Action / platformer games.
- FPS / camera-heavy games.
- RPG / menu-heavy games.

**The mapping is a starting hypothesis, not an ergonomic standard.**

---

## 6. Architecture

Implement the system using six logical layers.

```text
┌─────────────────────────────────────────┐
│              Android Touch              │
│       MotionEvent / Multi-Touch         │
└────────────────────┬────────────────────┘
                     │
                     ▼
┌─────────────────────────────────────────┐
│           Touch Tracking Layer          │
│                                         │
│  Pointer tracking                       │
│  Touch lifecycle                        │
│  Position and movement history          │
│  Timestamp tracking                     │
└────────────────────┬────────────────────┘
                     │
                     ▼
┌─────────────────────────────────────────┐
│          Finger Identity Layer          │
│                                         │
│  Calibrated finger anchors              │
│  Touch-to-anchor matching               │
│  Confidence estimation                  │
│  Hand drift detection                   │
└────────────────────┬────────────────────┘
                     │
                     ▼
┌─────────────────────────────────────────┐
│        Interaction Pattern Engine       │
│                                         │
│  Tap       Hold       Drag              │
│  Move      Joystick   Modifier          │
│                                         │
│  Independent pattern state machines     │
└────────────────────┬────────────────────┘
                     │
                     ▼
┌─────────────────────────────────────────┐
│           Gamepad Mapping Layer         │
│                                         │
│  Finger → Pattern → Gamepad action      │
│  Profile configuration                  │
│  Combination and conflict handling      │
└────────────────────┬────────────────────┘
                     │
                     ▼
┌─────────────────────────────────────────┐
│             HID Output Layer            │
│                                         │
│  Buttons / Analog axes / Triggers       │
│  Existing HID transport                 │
└─────────────────────────────────────────┘
```

The architecture must support replacing individual layers without requiring a full redesign.

In particular, interaction patterns must not call the HID transport directly.

---

## 7. Touch Tracking

The Touch Tracking Layer translates Android touch events into normalized pointer events.

Example:

```text
TouchDown(pointerId, position, timestamp)

TouchMove(pointerId, position, timestamp)

TouchUp(pointerId, position, timestamp)

TouchCancel(pointerId, timestamp)
```

Requirements:

- Track multiple simultaneous pointers.
- Maintain movement history independently.
- Correctly handle pointer addition and removal.
- Correctly handle Android touch cancellation.
- Preserve timestamps.
- Avoid unnecessary event buffering.

### Important constraint

Android pointer IDs do not represent persistent anatomical finger identities.

After a finger lifts, a subsequent touchdown may have a different pointer ID.

Therefore:

**Pointer tracking and finger identity must be separate.**

The system must never assume that a reused pointer ID refers to the same finger.

---

## 8. Finger Identity and Anchor Matching

### 8.1 Finger anchors

After calibration, each logical finger has a persistent anchor.

Example data model:

```typescript
interface FingerAnchor {
  fingerId: FingerId;

  position: Point;

  activationRegion: Region;

  confidence: number;

  enabled: boolean;
}
```

Types are illustrative and should be adapted to the project's implementation language.

Possible finger identities:

```text
LEFT_THUMB
LEFT_INDEX
LEFT_MIDDLE
LEFT_RING
LEFT_PINKY

RIGHT_THUMB
RIGHT_INDEX
RIGHT_MIDDLE
RIGHT_RING
RIGHT_PINKY
```

### 8.2 Touch matching

When a new pointer touches the screen:

1. Identify eligible calibrated anchors.
2. Calculate the positional match for each anchor.
3. Consider whether the anchor already owns an active pointer.
4. Estimate the confidence of the match.
5. Assign the pointer to the most appropriate anchor when sufficiently confident.
6. Otherwise reject the match or enter an explicit recovery state.

Matching must consider all active touches, not merely assign every pointer to the nearest anchor independently.

This prevents two simultaneous pointers from accidentally claiming the same logical finger.

### 8.3 Activation regions

Each anchor owns a configurable activation region.

A circular region may be used initially.

Later implementations may support:

- Elliptical regions.
- Directional tolerance.
- Per-finger landing distributions.
- Asymmetric boundaries.
- Confidence-based region adjustment.

Regions must not automatically expand into neighboring anchors without conflict detection.

### 8.4 Ambiguity handling

If a touchdown could belong to multiple fingers, the system should not blindly select the nearest one.

An ambiguous event should be observable and recorded.

However, always rejecting ambiguous input may be just as harmful as triggering the wrong button.

Therefore, we will measure both:

- False activation rate.
- Missed activation rate.

The final matching policy should balance these according to gameplay requirements.

### 8.5 No continuous arbitrary anchor movement

Anchors must remain sufficiently stable for users to develop muscle memory.

Do not reposition controls after every tap.

Any adaptive anchor updates must be bounded, confidence-based, and reversible.

Major layout changes require recalibration or explicit user approval.

---

## 9. Reusable Interaction Patterns

All interactions must follow a common lifecycle.

Conceptual interface:

```typescript
interface InteractionPattern {
  onTouchDown(event: FingerTouchEvent): void;

  onTouchMove(event: FingerTouchEvent): void;

  onTouchUp(event: FingerTouchEvent): void;

  onTouchCancel(): void;

  reset(): void;
}
```

Patterns emit semantic actions rather than HID reports.

Example output events:

```typescript
type ControlAction =
  | { type: "ButtonDown"; control: GamepadButton }
  | { type: "ButtonUp"; control: GamepadButton }
  | { type: "AxisChanged"; axis: GamepadAxis; value: number }
  | { type: "TriggerChanged"; trigger: GamepadTrigger; value: number };
```

The exact interface may differ, but the separation must remain.

### 9.1 Tap Pattern

Purpose:

- Discrete buttons.
- Shoulder buttons.
- Face buttons.
- Menu actions.

Behavior:

```text
Valid TouchDown → ButtonDown
TouchUp         → ButtonUp
TouchCancel     → ButtonUp
```

Must support long holds naturally.

### 9.2 Drag Pattern

Purpose:

- Directional actions.
- Short movement gestures.
- Experimental ring-finger controls.

Configuration:

```typescript
interface DragConfig {
  threshold: number;
  directionMode: "horizontal" | "vertical" | "four_way";
  activationMode: "on_threshold" | "on_release";
  returnToNeutral: boolean;
}
```

Examples:

```text
TouchDown
    |
    v
Movement exceeds threshold
    |
    v
Direction recognized
    |
    v
Semantic action emitted
```

Drag recognition must distinguish movement from ordinary contact jitter.

**A ring finger must not be assumed to work better with dragging than tapping.**

This is a UX hypothesis to test.

### 9.3 Analog Joystick Pattern

Purpose:

- Left analog stick.
- Right analog stick in applicable profiles.

Behavior:

- Touchdown starts the interaction.
- Drag displacement produces normalized X/Y values.
- Deadzone suppresses minor unintended movements.
- Output returns to neutral on release or cancellation.

Configuration includes:

- Anchor mode: fixed or floating.
- Maximum displacement.
- Deadzone.
- Response curve.
- Optional smoothing.

A joystick must not recenter merely because another finger touches or lifts.

### 9.4 Directional Selection Pattern

Purpose:

- Right-thumb selection of A/B/X/Y.
- D-Pad controls.
- Other multi-action finger zones.

Possible implementations:

```text
Directional Touch Zones
Directional Swipe
Touch + Move
Touch + Modifier
```

These are alternative implementations of the same conceptual control role.

The user must be able to switch between strategies through profile configuration.

### 9.5 Modifier Pattern

Purpose:

- Change another finger's mapped action.
- Support additional buttons without requiring a dedicated touch zone for each button.

Requirements:

- Explicit active/inactive state.
- Deterministic behavior.
- Support simultaneous multi-touch.
- No unintended mode switching.

Modifier combinations should be optional because they increase cognitive load.

### 9.6 Composite Patterns

The architecture may support composition.

Examples:

```text
Right Thumb
    |
    ├── Direction Selection
    |
    └── Tap Activation
```

```text
Ring Finger
    |
    ├── Short Drag
    |
    └── Optional Tap Fallback
```

Composition must have clear arbitration rules.

A single touch should not accidentally trigger unrelated patterns.

---

## 10. Calibration System

Calibration is a core UX feature, not merely a setup screen.

### 10.1 Initial calibration

Proposed workflow:

1. User places the tablet on a stable surface.
2. User enters calibration mode.
3. User naturally places both hands on the screen.
4. System collects touch positions over a short stable interval.
5. System identifies candidate finger anchors.
6. System confirms or assists with finger assignment.
7. System checks overlapping or ambiguous regions.
8. System activates the selected gamepad profile.
9. Existing resting contacts remain neutral until lifted.

Do not assume that ten simultaneous touch points can always be detected reliably.

The calibration flow must handle fewer available contacts and imperfect hardware behavior.

### 10.2 Finger identification

The system initially knows touch positions, not anatomical finger labels.

Possible strategies:

**Strategy A: Geometric assignment**

Use hand grouping and spatial ordering to estimate finger identity.

**Strategy B: Guided identification**

Ask users to lift or tap specific fingers during calibration.

**Strategy C: Hybrid**

Use geometry for an initial guess and guided confirmation where ambiguous.

The hybrid strategy is preferred.

### 10.3 Landing calibration

Resting position and active tapping position may differ.

After initial anchor detection, optionally ask users to tap selected controls several times.

Record:

- Resting position.
- Landing positions.
- Landing variation.
- Typical movement direction.
- Finger-specific accuracy.

Use these observations to improve activation regions.

### 10.4 Quick recalibration

Players must be able to recalibrate without navigating complicated menus.

Support an explicit quick-recalibration action.

Never silently recalibrate because several fingers happened to touch the display simultaneously.

Calibration must not accidentally output gamepad buttons.

### 10.5 Hand drift

Users may shift their hands during gameplay.

The system should detect possible drift without immediately changing control positions.

Possible signals:

- Multiple high-confidence landing points shifting in the same direction.
- Repeated near-miss touches.
- Increased positional error over time.

Response options:

- Small, bounded adjustment when safe.
- A nonintrusive warning.
- Quick recalibration.

Avoid abrupt repositioning during gameplay.

---

## 11. Interaction State and Reliability

The implementation must distinguish at least:

```text
UNCALIBRATED
CALIBRATING
NEUTRAL
ARMED
ACTIVE
CANCELLED
SUSPENDED
```

Individual fingers should maintain their own activation states.

### 11.1 Initial-touch suppression

Touches already present when gameplay begins must not generate button presses.

Only a subsequent valid activation should produce an action.

### 11.2 Release guarantees

Every ButtonDown must eventually produce a corresponding ButtonUp.

Release must occur when:

- The finger lifts.
- Android cancels the touch.
- Calibration begins.
- The user switches profiles.
- The controller is suspended.
- The connection is reset or the session ends, to the extent transport conditions permit.

On local suspension or reset, clear all logical input state and send a neutral HID report when the connection permits.

On reconnection, start from neutral rather than replaying stale pressed states.

### 11.3 Multi-finger concurrency

The system must support:

```text
Left thumb: moving

Left index: holding LT

Right index: tapping RT

Right thumb: selecting A
```

Each logical finger owns its own interaction state.

No gesture should unexpectedly cancel an unrelated finger's action.

### 11.4 Shared output controls

Multiple patterns may produce the same logical gamepad button.

The mapping layer must handle this safely.

For example:

```text
Finger A presses Button X
Finger B presses Button X
Finger A releases Button X
```

Button X must remain pressed until Finger B releases it.

Use source-aware aggregation or an equivalent mechanism.

### 11.5 Analog output arbitration

If multiple patterns target the same analog axis, the mapping layer must apply an explicit policy.

Possible policies:

- Exclusive ownership.
- Configured priority.
- Last active source, with safe release behavior.

Never rely on event ordering accidentally determining the result.

### 11.6 Mode transitions

Switching profile, entering calibration, pausing, or changing interaction patterns must safely terminate or migrate active gestures.

The default behavior is to release active controls and return to neutral before applying the new configuration.

---

## 12. UX Feedback

The primary interface is eyes-free.

Therefore, visual feedback must be helpful without being required for normal gameplay.

### During calibration

Display:

- Detected touch positions.
- Assigned finger identities.
- Activation regions.
- Ambiguous or overlapping anchors.
- Confidence indicators.

### During gameplay

Optionally display:

- Current logical finger states.
- Active gamepad buttons.
- Joystick positions.
- Possible calibration problems.
- Missed or ambiguous touches.

Feedback may include:

- Visual indicators.
- Optional sound.
- Optional vibration, if supported.

Do not assume that a whole-tablet vibration provides precise per-finger feedback.

Avoid frequent notifications that distract from gameplay.

A future desktop overlay may be considered, but is not required for the initial implementation.

---

## 13. Configuration and Profiles

Use data-driven profiles.

Example conceptual configuration:

```json
{
  "profile": "adaptive-action-v1",
  "fingers": {
    "LEFT_THUMB": {
      "pattern": "analog_joystick",
      "config": {
        "mode": "floating",
        "deadzone": 0.12
      },
      "output": "LEFT_STICK"
    },
    "LEFT_INDEX": {
      "pattern": "tap_hold",
      "output": "LT_DIGITAL"
    },
    "LEFT_MIDDLE": {
      "pattern": "tap_hold",
      "output": "LB"
    },
    "LEFT_RING": {
      "pattern": "directional_drag",
      "config": {
        "thresholdMm": 8
      },
      "output": "DPAD_VERTICAL"
    },
    "RIGHT_THUMB": {
      "pattern": "directional_face_buttons",
      "output": ["A", "B", "X", "Y"]
    },
    "RIGHT_INDEX": {
      "pattern": "tap_hold",
      "output": "RT_DIGITAL"
    }
  }
}
```

This configuration is illustrative.

The implementation should use an appropriate typed schema with validation.

Any trigger mapped digitally should output the appropriate minimum/maximum trigger value if required by the existing HID gamepad report format.

### Required capabilities

- Change the interaction pattern for any finger.
- Change the mapped gamepad action.
- Tune gesture thresholds.
- Enable or disable an individual finger.
- Switch profiles.
- Reset configuration.
- Preserve calibration and configuration separately.

Calibration describes the user's touch geometry.

A profile describes how gestures become controls.

These must not be conflated.

---

## 14. Performance Requirements

Touch-to-HID behavior must be responsive enough for real-time games.

Engineering priorities:

1. Process touch events without blocking the UI thread.
2. Avoid expensive computation during every touch event.
3. Avoid unnecessary memory allocation in hot paths.
4. Keep gesture recognition deterministic.
5. Minimize buffering and artificial gesture delays.
6. Handle multi-touch updates efficiently.

Do not add smoothing to discrete button actions by default.

Analog smoothing should be configurable and evaluated against additional latency.

Measure latency rather than assume the implementation is fast enough.

---

## 15. UX Evaluation

A functional controller is not sufficient evidence of a successful UX.

We will implement an experimental mode for measuring interaction reliability.

### 15.1 Test scenarios

**Test A: Blind tapping**

Calibrate finger anchors.

Ask users to look at the PC monitor and activate randomly requested buttons.

Record accuracy and activation latency.

**Test B: Repeated tapping**

Test repeated activation of the same control at increasing speeds.

Measure missed, duplicated, and incorrect activations.

**Test C: Simultaneous actions**

Test combinations such as:

```text
Move + Jump

Move + Aim + Shoot

Move + Jump + Shoot

Two face buttons simultaneously
```

**Test D: Hand drift**

Run an extended session.

Measure changes in landing position and activation reliability.

**Test E: Gesture comparison**

For the same finger, compare:

```text
Tap
vs
Short Drag
vs
Directional Move
```

This is particularly important for ring fingers.

**Test F: Right-thumb face buttons**

Compare:

```text
Directional Zones
vs
Directional Movement
vs
Modifier + Thumb
```

Measure speed, errors, comfort, and simultaneous-button limitations.

### 15.2 Metrics

Capture:

```text
Activation accuracy

False activation rate

Missed activation rate

Wrong-button rate

Touchdown-to-output latency

Requested-action response time

Calibration duration

Recalibration frequency

Landing-position variation

Simultaneous-action success rate

Subjective comfort and fatigue
```

These metrics must be evaluated separately.

A fast controller with frequent wrong-button activations is not necessarily better than a slightly slower, more reliable controller.

Initial success criteria should be treated as experimental targets and refined using real observations.

### 15.3 Debugging and instrumentation

Provide an optional diagnostic interface showing:

- Raw touch events.
- Current pointer ownership.
- Anchor match results.
- Confidence values.
- Pattern state transitions.
- Semantic control actions.
- HID output state.

Support exporting an anonymized diagnostic session for offline analysis.

Avoid collecting identifiable user data or transmitting touch history unless explicitly enabled.

---

## 16. MVP Implementation Plan

### Phase 0 — Hardware feasibility

Before implementing the complete system:

- Verify reliable simultaneous multi-touch on the target tablet.
- Confirm pointer behavior during repeated lifting and touchdown.
- Test touch recognition close to the screen edges.
- Verify the existing HID transport supports the required simultaneous buttons and axes.

If ten-point touch is unreliable, support a reduced-finger mode.

### Phase 1 — Touch and finger tracking

Implement:

- Multi-touch tracking.
- Finger anchors.
- Initial calibration.
- Touch-to-anchor matching.
- Debug visualization.

No complete gamepad mapping is required yet.

### Phase 2 — Interaction engine

Implement reusable:

- Tap / Hold.
- Drag.
- Analog joystick.
- Directional selection.

Build unit tests around their state transitions.

### Phase 3 — Gamepad mapping

Implement:

- Configurable finger mapping.
- Semantic action routing.
- Button aggregation.
- Analog axis handling.
- Existing HID integration.

### Phase 4 — Eyes-free UX

Implement:

- Quick recalibration.
- Landing-position measurements.
- Per-finger activation regions.
- Ambiguity detection.
- Hand drift diagnostics.

### Phase 5 — Evaluation

Implement:

- Blind tapping test.
- Repeated tapping test.
- Multi-finger combination test.
- Gesture comparison test.
- Longer-session drift test.

Use the findings to improve the default profile.

Do not introduce complex automatic adaptation until baseline usability has been measured.

---

## 17. Risks and Trade-offs

| Risk | Mitigation |
|---|---|
| Wrong finger matched after lift | Anchor confidence and assignment constraints |
| Natural rest point differs from tap point | Landing calibration |
| Finger anchors overlap | Calibration warnings and configurable regions |
| Hand drift | Explicit recalibration and bounded adaptation |
| Ring finger lacks independent movement | Replaceable interaction pattern |
| No tactile feedback | Larger tolerance regions and optional feedback |
| Right thumb cannot perform simultaneous face-button actions | Alternative profiles or additional finger mappings |
| Missing right-stick control in default layout | FPS-specific profile |
| Accidental presses during calibration | Neutral-state initialization |
| Stuck HID buttons | Guaranteed state cleanup and neutral reports |
| Slow gestures | Threshold tuning and direct action dispatch |
| Device supports fewer than ten simultaneous touches | Reduced-finger mode |
| Too many gesture combinations | Simple defaults and optional advanced patterns |

---

## 18. Alternatives Considered

### Fixed virtual gamepad layout

Rejected as the primary design.

A fixed layout requires users to adapt their fingers to the screen controls, often while looking at the tablet.

However, it remains useful as a baseline for UX comparisons.

### Lift-to-Activate

Rejected as the default button behavior.

Lifting fingers may unintentionally trigger controls when users reposition or relax their hands.

Tap-to-Activate provides a clearer intentional action.

### All fingers use Tap

Rejected as a universal rule.

Thumbs and other fingers have different movement capabilities.

Some controls require continuous analog movement.

### Hardcoded finger gestures

Rejected.

Different users and games require different interaction patterns.

### Automatic continuous recalibration

Deferred.

Unrestricted adaptation can make controls unpredictable and interfere with muscle memory.

---

## 19. Acceptance Criteria

The initial architecture is acceptable when:

1. Touch tracking supports multiple simultaneous pointers.
2. Calibration produces persistent logical finger anchors.
3. Initial resting touches do not trigger gamepad actions.
4. Lift-and-tap activates the correctly mapped control.
5. A finger can hold a button by remaining in contact.
6. Tap and Drag can be assigned to different fingers.
7. Any finger's interaction pattern can be replaced through configuration without modifying touch tracking or HID transport.
8. Joystick dragging and button tapping can occur simultaneously.
9. Ambiguous touch assignments are detectable.
10. Touch cancellation and mode transitions do not leave stuck logical buttons.
11. Profile switching safely resets active outputs.
12. The system provides enough diagnostics to evaluate missed and incorrect activations.
13. The user can recalibrate without restarting the application.
14. The implementation includes automated tests for interaction state machines and mapping behavior.
15. The first eyes-free UX experiment can be conducted and measured.

These are engineering acceptance criteria, not proof that the UX hypothesis has succeeded.

---

## 20. Instructions to the Coding Agent

Before implementation:

1. Inspect the existing Codex Micro Tablet architecture.
2. Identify the Android touch event handling implementation.
3. Identify the gamepad state representation and HID transport.
4. Determine which existing components can be reused.
5. Confirm target hardware constraints where possible.
6. Propose an implementation plan consistent with this ADR.

During implementation:

- Prefer incremental changes.
- Preserve existing gamepad functionality where practical.
- Introduce clear interfaces between touch tracking, calibration, patterns, mapping, and HID.
- Avoid hardcoded mappings inside touch event handlers.
- Keep recognition logic independently testable.
- Separate experimental UX parameters from transport logic.
- Add diagnostic instrumentation early.
- Document decisions that differ from this ADR.

Do not implement every proposed gesture immediately.

Prioritize a working vertical slice:

**Calibration → Finger Matching → Tap Pattern → Semantic Action → HID Button**

Then extend it with:

**Thumb Drag → Joystick Axis → HID Output**

The first milestone is a reliably functioning eyes-free input prototype.

The final goal is not a controller with the most features.

**The final goal is a controller that users can operate naturally, accurately, and comfortably without looking away from their game.**

---

## 21. Decision Summary

We will develop a configurable, finger-adaptive touchscreen input system instead of a conventional virtual gamepad.

The architecture separates:

**Touch Tracking → Finger Identification → Interaction Patterns → Gamepad Mapping → HID Output**

Tap, Drag, Joystick, Directional Move, and Modifier interactions are interchangeable building blocks.

Calibration and reliability mechanisms allow the layout to adapt to the user's hands without sacrificing predictability.

The user experience will be evaluated through actual eyes-free operation, error rates, simultaneous controls, responsiveness, and comfort.

**Architecture should enable experimentation; measured UX should determine the final controls.**