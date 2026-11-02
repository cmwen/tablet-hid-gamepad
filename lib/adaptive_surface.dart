import 'dart:async';
import 'package:flutter/material.dart';
import 'adaptive_input.dart';

/// Opt-in experiment. Calibration and profiles are deliberately session-local.
class AdaptiveSurface extends StatefulWidget {
  const AdaptiveSurface({super.key, required this.input, this.onReset});
  final AdaptiveInput input;
  final VoidCallback? onReset;
  @override
  State<AdaptiveSurface> createState() => _AdaptiveSurfaceState();
}

class _AdaptiveSurfaceState extends State<AdaptiveSurface> {
  Finger selected = Finger.leftThumb;
  Timer? captureTimer;
  TouchPoint? captureOrigin;
  int? capturePointer;
  Size? surfaceSize;
  AdaptiveInput get input => widget.input;
  void suspend() {
    final reset = widget.onReset;
    if (reset != null) {
      reset();
    } else {
      input.suspend();
    }
  }

  TouchPoint point(Offset value) => TouchPoint(value.dx, value.dy);
  void cancelCapture() {
    captureTimer?.cancel();
    captureTimer = null;
    captureOrigin = null;
    capturePointer = null;
  }

  void down(PointerDownEvent event) {
    input.down(event.pointer, point(event.localPosition), event.timeStamp);
    if (input.phase == InputPhase.calibrating) {
      cancelCapture();
      final start = point(event.localPosition);
      captureOrigin = start;
      capturePointer = event.pointer;
      final finger = selected;
      captureTimer = Timer(const Duration(milliseconds: 500), () {
        if (!mounted || selected != finger) return;
        final current = input.touches[event.pointer];
        if (current != null && current.distance(start) <= 8) {
          setState(() => input.capture(finger, event.pointer));
        }
      });
    }
    setState(() {});
  }

  void move(PointerMoveEvent event) {
    input.move(event.pointer, point(event.localPosition), event.timeStamp);
    if (capturePointer == event.pointer &&
        captureOrigin != null &&
        point(event.localPosition).distance(captureOrigin!) > 8) {
      cancelCapture();
      input.diagnostic = 'Moved during capture: lift and rest again';
    }
    setState(() {});
  }

  void up(PointerEvent event) {
    if (capturePointer == event.pointer) cancelCapture();
    setState(() => input.up(event.pointer));
  }

  @override
  void dispose() {
    cancelCapture();
    // Parent owns transport cleanup on disposal.
    input.suspend();
    super.dispose();
  }

  void configure() async {
    cancelCapture();
    suspend();
    setState(() {});
    var finger = selected;
    var binding = input.profile.bindings[finger] ?? FingerBinding();
    var pattern = binding.pattern;
    var button = binding.button;
    var left = binding.leftStick;
    var enabled = input.profile.bindings.containsKey(finger);
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Finger mapping'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButton<Finger>(
                  value: finger,
                  isExpanded: true,
                  items: [
                    for (final f in Finger.values)
                      DropdownMenuItem(value: f, child: Text(f.name)),
                  ],
                  onChanged: (value) => update(() {
                    finger = value!;
                    binding = input.profile.bindings[finger] ?? FingerBinding();
                    pattern = binding.pattern;
                    button = binding.button;
                    left = binding.leftStick;
                    enabled = input.profile.bindings.containsKey(finger);
                  }),
                ),
                SwitchListTile(
                  title: const Text('Enabled'),
                  value: enabled,
                  onChanged: (value) => update(() => enabled = value),
                ),
                DropdownButton<PatternKind>(
                  value: pattern,
                  isExpanded: true,
                  items: [
                    for (final kind in PatternKind.values)
                      DropdownMenuItem(value: kind, child: Text(kind.name)),
                  ],
                  onChanged: (value) => update(() => pattern = value!),
                ),
                if (pattern == PatternKind.tapHold)
                  DropdownButton<int>(
                    value: button,
                    isExpanded: true,
                    items: [
                      for (var i = 0; i < 16; i++)
                        DropdownMenuItem(
                          value: i,
                          child: Text(
                            'HID button ${i + 1}${i == 11
                                ? ' (LT)'
                                : i == 12
                                ? ' (RT)'
                                : ''}',
                          ),
                        ),
                    ],
                    onChanged: (value) => update(() => button = value!),
                  ),
                if (pattern == PatternKind.joystick)
                  SwitchListTile(
                    title: const Text('Left stick (off = right)'),
                    value: left,
                    onChanged: (value) => update(() => left = value),
                  ),
                const Text(
                  'One owner per stick. Changes pause play. Calibration and mappings last for this screen session.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final bindings = {...input.profile.bindings};
                if (enabled) {
                  bindings[finger] = FingerBinding(
                    pattern: pattern,
                    button: button,
                    leftStick: left,
                  );
                } else {
                  bindings.remove(finger);
                }
                try {
                  input.changeProfile(AdaptiveProfile(bindings));
                  input.anchors.removeWhere((f, _) => !bindings.containsKey(f));
                  Navigator.pop(context);
                } on ArgumentError {
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'That stick already has an owner. Change its mapping first.',
                      ),
                    ),
                  );
                }
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Wrap(
        spacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilledButton(
            onPressed: () {
              cancelCapture();
              setState(() {
                suspend();
                input.beginCalibration();
              });
            },
            child: const Text('Calibrate / reset'),
          ),
          DropdownButton<Finger>(
            value: selected,
            items: [
              for (final f in Finger.values)
                DropdownMenuItem(value: f, child: Text(f.name)),
            ],
            onChanged: (value) {
              cancelCapture();
              setState(() => selected = value!);
            },
          ),
          FilledButton(
            onPressed: input.anchors.isEmpty
                ? null
                : () {
                    cancelCapture();
                    setState(() {
                      if (input.phase == InputPhase.playing) suspend();
                      input.play();
                    });
                  },
            child: const Text('Play / resume'),
          ),
          TextButton(
            onPressed: () {
              cancelCapture();
              setState(suspend);
            },
            child: const Text('Pause'),
          ),
          TextButton(onPressed: configure, child: const Text('Mappings')),
        ],
      ),
      Text(
        '${input.phase.name} · ${input.anchors.length}/10 anchors · contacts ${input.touches.length} (peak ${input.peakContacts}) · accepted ${input.accepted} · rejected ${input.rejected} · ambiguous ${input.ambiguous}',
        style: const TextStyle(fontSize: 12),
      ),
      SizedBox(
        height: 40,
        child: Center(
          child: Text(
            input.diagnostic,
            maxLines: 2,
            textAlign: TextAlign.center,
          ),
        ),
      ),
      const Text(
        'Select each finger, touch and hold still 0.5s. Repeat, then Play. Fewer fingers are supported.',
        style: TextStyle(fontSize: 12),
      ),
      Expanded(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            if (surfaceSize != null && surfaceSize != size) {
              // Coordinates belong to this surface geometry; never retain stale anchors.
              cancelCapture();
              suspend();
              input.anchors.clear();
              input.diagnostic = 'Surface resized: recalibrate';
            }
            surfaceSize = size;
            return Listener(
              key: const ValueKey('adaptive-touch-surface'),
              behavior: HitTestBehavior.opaque,
              onPointerDown: down,
              onPointerMove: move,
              onPointerUp: up,
              onPointerCancel: up,
              child: CustomPaint(
                painter: _AnchorPainter(input),
                child: const SizedBox.expand(),
              ),
            );
          },
        ),
      ),
    ],
  );
}

class _AnchorPainter extends CustomPainter {
  _AnchorPainter(this.input);
  final AdaptiveInput input;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xff132c35),
    );
    for (final entry in input.anchors.entries) {
      final active = input.states[entry.key] == FingerPhase.active;
      final center = Offset(entry.value.x, entry.value.y);
      canvas.drawCircle(
        center,
        input.profile.bindings[entry.key]!.radius,
        Paint()
          ..color = active
              ? Colors.orangeAccent
              : Colors.tealAccent.withValues(alpha: .35),
      );
      final text = TextPainter(
        text: TextSpan(
          text:
              '${entry.key.name}\n${input.states[entry.key]?.name ?? 'captured'}',
          style: const TextStyle(color: Colors.white, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, center + const Offset(-25, 30));
    }
    for (final entry in input.touches.entries) {
      canvas.drawCircle(
        Offset(entry.value.x, entry.value.y),
        8,
        Paint()..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(_AnchorPainter oldDelegate) => true;
}
