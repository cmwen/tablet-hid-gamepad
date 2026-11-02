import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tablet_hid_gamepad/main.dart';
import 'package:tablet_hid_gamepad/adaptive_input.dart';
import 'package:tablet_hid_gamepad/adaptive_surface.dart';

void main() {
  testWidgets(
    'guided reduced-finger calibration suppresses rest then activates',
    (tester) async {
      final actions = <ControlAction>[];
      final input = AdaptiveInput(actions.add);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: AdaptiveSurface(input: input)),
        ),
      );
      await tester.tap(find.text('Calibrate / reset'));
      await tester.pump();
      // Default left thumb is a joystick: use it to validate stable capture.
      final location = tester.getCenter(
        find.byKey(const ValueKey('adaptive-touch-surface')),
      );
      final resting = await tester.startGesture(location, pointer: 1);
      await tester.pump(const Duration(milliseconds: 510));
      expect(input.anchors.length, 1);
      await tester.tap(find.text('Play / resume'));
      await tester.pump();
      expect(actions, isEmpty);
      await resting.up();
      await tester.pump();
      final active = await tester.startGesture(location, pointer: 2);
      await active.moveBy(const Offset(65, 0));
      await tester.pump();
      expect((actions.last as StickAction).x, 1);
      await active.cancel();
      await tester.pump();
      expect((actions.last as StickAction).x, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'rapid button tap edges survive an in-flight report; lifecycle discards backlog',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final reports = <List<int>>[];
      Completer<bool>? blocked;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('tablet_hid_gamepad/hid'),
        (call) async {
          if (call.method == 'status') return {'connected': true};
          if (call.method == 'report') {
            reports.add(List<int>.from(call.arguments['body']));
            if (blocked != null) {
              final wait = blocked!;
              blocked = null;
              return wait.future;
            }
          }
          return null;
        },
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          const MethodChannel('tablet_hid_gamepad/hid'),
          null,
        ),
      );
      await tester.pumpWidget(const GamepadApp());
      await tester.pump();
      reports.clear();
      final gate = Completer<bool>();
      blocked = gate;
      final hold = await tester.startGesture(
        tester.getCenter(find.text('B')),
        pointer: 1,
      );
      await tester.pump();
      final tap = await tester.startGesture(
        tester.getCenter(find.text('A')),
        pointer: 2,
      );
      await tap.up();
      await tester.pump();
      gate.complete(true);
      await tester.pump();
      expect(reports.map((r) => r[0] & 3).toList(), [2, 3, 2]);
      await hold.up();
      await tester.pump();
      final gate2 = Completer<bool>();
      blocked = gate2;
      final held = await tester.startGesture(
        tester.getCenter(find.text('B')),
        pointer: 3,
      );
      await tester.pump();
      final stale = await tester.startGesture(
        tester.getCenter(find.text('A')),
        pointer: 4,
      );
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      final before = reports.length;
      gate2.complete(true);
      await tester.pump();
      expect(reports.skip(before).every((r) => r[0] == 0 && r[1] == 0), true);
      await held.cancel();
      await stale.cancel();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('queue overflow fails closed to neutral', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final reports = <List<int>>[];
    Completer<bool>? blocked;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('tablet_hid_gamepad/hid'),
      (call) async {
        if (call.method == 'status') return {'connected': true};
        if (call.method == 'report') {
          reports.add(List<int>.from(call.arguments['body']));
          if (blocked != null) {
            final wait = blocked!;
            blocked = null;
            return wait.future;
          }
        }
        return null;
      },
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(
        const MethodChannel('tablet_hid_gamepad/hid'),
        null,
      ),
    );
    await tester.pumpWidget(const GamepadApp());
    await tester.pump();
    reports.clear();
    final gate = Completer<bool>();
    blocked = gate;
    final hold = await tester.startGesture(
      tester.getCenter(find.text('B')),
      pointer: 1,
    );
    await tester.pump();
    for (var i = 0; i < 129; i++) {
      final tap = await tester.startGesture(
        tester.getCenter(find.text('A')),
        pointer: 2,
      );
      await tap.up();
    }
    await tester.pump();
    gate.complete(true);
    await tester.pump();
    expect(reports.map((r) => r[0]).toList(), [2, 0]);
    await hold.cancel();
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('adaptive experiment is reachable from fixed controller', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const GamepadApp());
    await tester.pump();
    await tester.tap(find.byTooltip('Adaptive fingers (experimental)'));
    await tester.pump();
    expect(find.text('Calibrate / reset'), findsOneWidget);
    await tester.tap(find.byTooltip('Use fixed gamepad'));
    await tester.pump();
    expect(find.text('A'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
