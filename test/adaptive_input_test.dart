import 'package:flutter_test/flutter_test.dart';
import 'package:tablet_hid_gamepad/adaptive_input.dart';
import 'package:tablet_hid_gamepad/gamepad.dart';

const zero = Duration.zero;
const a = TouchPoint(100, 100);
const b = TouchPoint(220, 100);
void main() {
  late GamepadState pad;
  late ActionMapper mapper;
  late AdaptiveInput input;
  setUp(() {
    pad = GamepadState();
    mapper = ActionMapper(button: pad.button, stick: pad.stick);
    input = AdaptiveInput(mapper.apply);
  });
  void calibrate() {
    input.beginCalibration();
    input.down(1, a, zero);
    expect(input.capture(Finger.rightThumb, 1), true);
    input.down(2, b, zero);
    expect(input.capture(Finger.leftThumb, 2), true);
    input.play();
  }

  test('resting contacts stay neutral; reused pointer matches new finger', () {
    calibrate();
    expect(pad.buttons, isEmpty);
    input.move(1, const TouchPoint(110, 110), zero);
    expect(pad.buttons, isEmpty);
    input.up(1);
    input.down(40, a, const Duration(milliseconds: 200));
    expect(pad.buttons, {0});
    input.move(40, const TouchPoint(500, 500), zero);
    expect(pad.buttons, {0}); // A hold retains ownership outside its region.
    input.up(40);
    expect(pad.buttons, isEmpty);
    input.up(2);
    input.down(40, b, zero);
    input.move(40, const TouchPoint(285, 100), zero);
    expect(pad.lx, 1);
    expect(pad.buttons, isEmpty);
  });
  test('joystick and button run independently; cancellation centers axes', () {
    calibrate();
    input.up(1);
    input.up(2);
    input.down(5, b, zero);
    input.move(5, const TouchPoint(285, 100), zero);
    input.down(6, a, zero);
    expect(pad.buttons, {0});
    expect(pad.lx, 1);
    input.up(6);
    expect(pad.lx, 1);
    input.up(5);
    expect(pad.lx, 0);
    input.down(7, a, zero);
    input.suspend();
    expect(pad.buttons, isEmpty);
    expect(input.owners, isEmpty);
    input.play();
    expect(pad.buttons, isEmpty);
    input.down(8, a, zero);
    expect(pad.buttons, {0});
    input.beginCalibration();
    expect(pad.buttons, isEmpty);
  });
  test('occupied and unmatched contacts are rejected, not remapped', () {
    calibrate();
    input.up(1);
    input.down(20, a, zero);
    input.down(21, a, zero);
    expect(input.owners.containsKey(21), false);
    input.up(21);
    expect(pad.buttons, {0});
    input.down(22, const TouchPoint(900, 900), zero);
    expect(input.rejected, 2);
    expect(input.peakContacts, 3);
  });
  test(
    'overlap calibration rejected; ambiguous future profile rejected at match',
    () {
      input.beginCalibration();
      input.down(1, a, zero);
      input.capture(Finger.rightThumb, 1);
      input.down(2, const TouchPoint(120, 100), zero);
      expect(input.capture(Finger.leftIndex, 2), false);
      input.up(1);
      input.up(2);
      // Simulate a profile region expansion over separately stored calibration.
      input.anchors[Finger.leftIndex] = const TouchPoint(140, 100);
      input.play();
      input.down(3, const TouchPoint(120, 100), zero);
      expect(input.ambiguous, 1);
      expect(pad.buttons, isEmpty);
    },
  );
  test('shared button ownership survives first source release', () {
    mapper.apply(const ButtonAction(Finger.leftIndex, 0, true));
    mapper.apply(const ButtonAction(Finger.rightIndex, 0, true));
    mapper.apply(const ButtonAction(Finger.leftIndex, 0, false));
    expect(pad.buttons, {0});
    mapper.apply(const ButtonAction(Finger.rightIndex, 0, false));
    expect(pad.buttons, isEmpty);
  });
  test(
    'profile change releases controls, preserves anchors and requires resume',
    () {
      calibrate();
      input.up(1);
      input.down(10, a, zero);
      input.changeProfile(
        AdaptiveProfile({Finger.rightThumb: FingerBinding(button: 12)}),
      );
      expect(pad.buttons, isEmpty);
      expect(input.anchors.length, 1);
      expect(input.anchors[Finger.rightThumb], a);
      expect(input.phase, InputPhase.suspended);
      input.play();
      input.down(11, a, zero);
      expect(pad.buttons, {12});
      input.play();
      expect(pad.buttons, isEmpty);
      expect(input.states[Finger.rightThumb], FingerPhase.neutral);
    },
  );
  test('disabled calibrated fingers cannot survive a profile change', () {
    calibrate();
    input.changeProfile(AdaptiveProfile({Finger.rightThumb: FingerBinding()}));
    expect(input.anchors.keys, [Finger.rightThumb]);
    input.beginCalibration();
    input.down(30, a, zero);
    expect(input.capture(Finger.leftThumb, 30), false);
    expect(input.capture(Finger.rightThumb, 30), true);
  });
  test('binding validates thresholds and explicit exclusive axis policy', () {
    expect(() => FingerBinding(button: 16), throwsArgumentError);
    expect(() => FingerBinding(radius: double.nan), throwsArgumentError);
    expect(() => FingerBinding(deadzone: 1), throwsArgumentError);
    expect(
      () => AdaptiveProfile({
        Finger.leftThumb: FingerBinding(pattern: PatternKind.joystick),
        Finger.rightThumb: FingerBinding(pattern: PatternKind.joystick),
      }),
      throwsArgumentError,
    );
  });
  test('joystick deadzone and radial clamp are deterministic', () {
    final actions = <ControlAction>[];
    final pattern = JoystickPattern(
      Finger.leftThumb,
      FingerBinding(pattern: PatternKind.joystick),
      a,
      actions.add,
    );
    pattern.down(a);
    pattern.move(const TouchPoint(101, 101));
    expect((actions.last as StickAction).x, 0);
    pattern.move(const TouchPoint(230, 230));
    final result = actions.last as StickAction;
    expect(result.x, closeTo(.707106, .00001));
    pattern.release();
    expect((actions.last as StickAction).x, 0);
  });
}
