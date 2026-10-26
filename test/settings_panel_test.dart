import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tablet_hid_gamepad/main.dart';

void main() {
  testWidgets(
    'text preview confirms, persists and undoes through shared settings',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var saved = <String, Object>{
        'layout': 'full',
        'leftDeadzone': 8,
        'rightDeadzone': 8,
      };
      var writes = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('tablet_hid_gamepad/hid'),
        (call) async {
          if (call.method == 'getLayout') return saved['layout'];
          if (call.method == 'getSettings') return saved;
          if (call.method == 'status') return <String, Object>{};
          if (call.method == 'setSettings') {
            saved = Map<String, Object>.from(call.arguments as Map);
            writes++;
          }
          return null;
        },
      );
      await tester.pumpWidget(const GamepadApp());
      await tester.pumpAndSettle();
      expect(
        tester.widget<StickControl>(find.byType(StickControl).first).deadzone,
        .08,
      );
      await tester.tap(find.byTooltip('Controller settings'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'set layout to simple-rpg and set left deadzone to 12',
      );
      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();
      expect(writes, 0);
      expect(find.text('Layout: full → simple-rpg'), findsOneWidget);
      await tester.ensureVisible(find.text('Confirm changes'));
      await tester.tap(find.text('Confirm changes'));
      await tester.pumpAndSettle();
      expect(saved['layout'], 'simple-rpg');
      expect(saved['leftDeadzone'], 12);
      expect(writes, 1);
      await tester.ensureVisible(find.text('Undo last change'));
      await tester.tap(find.text('Undo last change'));
      await tester.pumpAndSettle();
      expect(saved['layout'], 'full');
      expect(saved['leftDeadzone'], 8);
      expect(writes, 2);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'persisted independent deadzones load and leave right stick unchanged',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('tablet_hid_gamepad/hid'),
        (call) async {
          if (call.method == 'getLayout') return 'full';
          if (call.method == 'getSettings') {
            return {'leftDeadzone': 12, 'rightDeadzone': 8};
          }
          if (call.method == 'status') return <String, Object>{};
          return null;
        },
      );
      await tester.pumpWidget(const GamepadApp());
      await tester.pumpAndSettle();
      final sticks = tester
          .widgetList<StickControl>(find.byType(StickControl))
          .toList();
      expect(sticks.first.deadzone, .12);
      expect(sticks.last.deadzone, .08);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
