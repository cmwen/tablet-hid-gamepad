import 'dart:math';

enum Finger {
  leftThumb,
  leftIndex,
  leftMiddle,
  leftRing,
  leftPinky,
  rightThumb,
  rightIndex,
  rightMiddle,
  rightRing,
  rightPinky,
}

enum PatternKind { tapHold, joystick }

enum FingerPhase { neutral, armed, active }

enum InputPhase { uncalibrated, calibrating, playing, suspended }

class TouchPoint {
  const TouchPoint(this.x, this.y);
  final double x, y;
  double distance(TouchPoint other) =>
      sqrt(pow(x - other.x, 2) + pow(y - other.y, 2));
}

class FingerBinding {
  FingerBinding({
    this.pattern = PatternKind.tapHold,
    this.button = 0,
    this.leftStick = true,
    this.radius = 28,
    this.travel = 65,
    this.deadzone = .12,
  }) {
    if (button < 0 ||
        button > 15 ||
        !radius.isFinite ||
        radius <= 0 ||
        !travel.isFinite ||
        travel <= 0 ||
        !deadzone.isFinite ||
        deadzone < 0 ||
        deadzone >= 1) {
      throw ArgumentError('Invalid adaptive binding');
    }
  }
  final PatternKind pattern;
  final int button;
  final bool leftStick;
  final double radius, travel, deadzone;
}

class AdaptiveProfile {
  AdaptiveProfile(Map<Finger, FingerBinding> bindings)
    : bindings = Map.unmodifiable(bindings) {
    // Axes use exclusive ownership, validated before any input is accepted.
    for (final left in [true, false]) {
      if (bindings.values
              .where(
                (b) => b.pattern == PatternKind.joystick && b.leftStick == left,
              )
              .length >
          1) {
        throw ArgumentError('A stick can have only one owner');
      }
    }
  }
  final Map<Finger, FingerBinding> bindings;
  factory AdaptiveProfile.initial() => AdaptiveProfile({
    for (final finger in Finger.values)
      finger: finger == Finger.leftThumb
          ? FingerBinding(pattern: PatternKind.joystick)
          : FingerBinding(
              button: switch (finger) {
                Finger.leftIndex => 11,
                Finger.leftMiddle => 4,
                Finger.leftRing => 2,
                Finger.leftPinky => 6,
                Finger.rightThumb => 0,
                Finger.rightIndex => 12,
                Finger.rightMiddle => 5,
                Finger.rightRing => 3,
                Finger.rightPinky => 7,
                _ => 0,
              },
            ),
  });
}

sealed class ControlAction {
  const ControlAction(this.source);
  final Finger source;
}

class ButtonAction extends ControlAction {
  const ButtonAction(super.source, this.button, this.down);
  final int button;
  final bool down;
}

class StickAction extends ControlAction {
  const StickAction(super.source, this.left, this.x, this.y);
  final bool left;
  final double x, y;
}

abstract class InteractionPattern {
  void down(TouchPoint point);
  void move(TouchPoint point);
  void release();
}

class TapHoldPattern implements InteractionPattern {
  TapHoldPattern(this.finger, this.binding, this.emit);
  final Finger finger;
  final FingerBinding binding;
  final void Function(ControlAction) emit;
  @override
  void down(TouchPoint point) =>
      emit(ButtonAction(finger, binding.button, true));
  @override
  void move(TouchPoint point) {}
  @override
  void release() => emit(ButtonAction(finger, binding.button, false));
}

class JoystickPattern implements InteractionPattern {
  JoystickPattern(this.finger, this.binding, this.origin, this.emit);
  final Finger finger;
  final FingerBinding binding;
  final TouchPoint origin;
  final void Function(ControlAction) emit;
  @override
  void down(TouchPoint point) => move(point);
  @override
  void move(TouchPoint point) {
    final x = (point.x - origin.x) / binding.travel;
    final y = (point.y - origin.y) / binding.travel;
    final length = sqrt(x * x + y * y);
    final magnitude = ((length - binding.deadzone) / (1 - binding.deadzone))
        .clamp(0.0, 1.0);
    emit(
      StickAction(
        finger,
        binding.leftStick,
        length == 0 ? 0 : x / length * magnitude,
        length == 0 ? 0 : y / length * magnitude,
      ),
    );
  }

  @override
  void release() => emit(StickAction(finger, binding.leftStick, 0, 0));
}

/// Tracks pointer lifetimes separately from persistent, explicitly labeled anchors.
class AdaptiveInput {
  AdaptiveInput(this.emit, {AdaptiveProfile? profile})
    : profile = profile ?? AdaptiveProfile.initial();
  final void Function(ControlAction) emit;
  AdaptiveProfile profile;
  InputPhase phase = InputPhase.uncalibrated;
  final anchors = <Finger, TouchPoint>{};
  final touches = <int, TouchPoint>{};
  final timestamps = <int, Duration>{};
  final owners = <int, Finger>{};
  final states = <Finger, FingerPhase>{};
  final _patterns = <Finger, InteractionPattern>{};
  int rejected = 0, ambiguous = 0, accepted = 0, peakContacts = 0;
  String diagnostic = 'Choose Calibrate to begin';
  void beginCalibration() {
    suspend();
    anchors.clear();
    states.clear();
    phase = InputPhase.calibrating;
    diagnostic = 'Choose a finger; rest it inside the surface for 0.5 seconds';
  }

  bool capture(Finger finger, int pointer) {
    final point = touches[pointer];
    if (phase != InputPhase.calibrating || point == null) return false;
    if (!profile.bindings.containsKey(finger)) {
      diagnostic = 'Enable this finger in Mappings before calibration';
      return false;
    }
    if (anchors.entries.any(
      (e) =>
          e.key != finger &&
          e.value.distance(point) <
              profile.bindings[finger]!.radius +
                  profile.bindings[e.key]!.radius,
    )) {
      diagnostic = 'Overlapping anchors: move apart or use fewer fingers';
      return false;
    }
    anchors[finger] = point;
    diagnostic = 'Captured ${finger.name}; choose the next finger or Play';
    return true;
  }

  void play() {
    if (anchors.isEmpty) return;
    for (final pattern in _patterns.values) {
      pattern.release();
    }
    _patterns.clear();
    owners.clear();
    states.clear();
    for (final finger in anchors.keys) {
      states[finger] = FingerPhase.armed;
    }
    // Existing contacts are assigned but never activated until they lift.
    for (final entry in touches.entries) {
      final finger = _match(entry.value);
      if (finger != null) {
        owners[entry.key] = finger;
        states[finger] = FingerPhase.neutral;
      }
    }
    phase = InputPhase.playing;
    diagnostic = 'Lift each resting finger before its first action';
  }

  Finger? _match(TouchPoint point) {
    // Include occupied regions in ambiguity checks: never redirect an occupied
    // finger's second contact to a neighbor.
    final candidates = anchors.keys
        .where(
          (f) =>
              profile.bindings.containsKey(f) &&
              point.distance(anchors[f]!) <= profile.bindings[f]!.radius,
        )
        .toList();
    if (candidates.length > 1) {
      ambiguous++;
      diagnostic = 'Ambiguous contact rejected';
      return null;
    }
    if (candidates.isEmpty || owners.containsValue(candidates.single)) {
      rejected++;
      diagnostic = 'Unmatched or occupied contact rejected';
      return null;
    }
    return candidates.single;
  }

  void down(int pointer, TouchPoint point, Duration time) {
    if (touches.containsKey(pointer)) up(pointer);
    touches[pointer] = point;
    timestamps[pointer] = time;
    peakContacts = max(peakContacts, touches.length);
    if (phase != InputPhase.playing) return;
    final finger = _match(point);
    if (finger == null) return;
    owners[pointer] = finger;
    if (states[finger] != FingerPhase.armed) return;
    final binding = profile.bindings[finger]!;
    final pattern = switch (binding.pattern) {
      PatternKind.tapHold => TapHoldPattern(finger, binding, emit),
      PatternKind.joystick => JoystickPattern(finger, binding, point, emit),
    };
    _patterns[finger] = pattern;
    states[finger] = FingerPhase.active;
    accepted++;
    pattern.down(point);
    diagnostic = '${finger.name}: active';
  }

  void move(int pointer, TouchPoint point, Duration time) {
    if (!touches.containsKey(pointer)) return;
    touches[pointer] = point;
    timestamps[pointer] = time;
    final finger = owners[pointer];
    if (finger != null) _patterns[finger]?.move(point);
  }

  void up(int pointer) {
    touches.remove(pointer);
    timestamps.remove(pointer);
    final finger = owners.remove(pointer);
    if (finger == null) return;
    _patterns.remove(finger)?.release();
    states[finger] = FingerPhase.armed;
  }

  void suspend() {
    for (final pattern in _patterns.values) {
      pattern.release();
    }
    _patterns.clear();
    touches.clear();
    timestamps.clear();
    owners.clear();
    states.clear();
    phase = InputPhase.suspended;
  }

  void changeProfile(AdaptiveProfile next) {
    suspend();
    profile = next;
    anchors.removeWhere((finger, _) => !next.bindings.containsKey(finger));
  }
}

/// Source-aware button ownership; a release cannot cancel another finger's hold.
class ActionMapper {
  ActionMapper({required this.button, required this.stick});
  final void Function(int, bool) button;
  final void Function(bool, double, double) stick;
  final _sources = <int, Set<Finger>>{};
  void apply(ControlAction action) {
    switch (action) {
      case ButtonAction():
        final sources = _sources.putIfAbsent(action.button, () => {});
        final before = sources.isNotEmpty;
        if (action.down) {
          sources.add(action.source);
        } else {
          sources.remove(action.source);
        }
        if (before != sources.isNotEmpty) {
          button(action.button, sources.isNotEmpty);
        }
      case StickAction():
        stick(action.left, action.x, action.y);
    }
  }

  void reset() {
    for (final entry in _sources.entries) {
      if (entry.value.isNotEmpty) button(entry.key, false);
    }
    _sources.clear();
    stick(true, 0, 0);
    stick(false, 0, 0);
  }
}
