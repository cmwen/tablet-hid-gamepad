#!/usr/bin/env python3
"""Prepare test-only Dart defines from the canonical command fixture."""
import argparse
import json
from pathlib import Path

root = Path(__file__).resolve().parents[1]
commands = json.loads((root / "test/data/commands.json").read_text())
assert len(commands) == 30
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("output", nargs="?", default="/tmp/gamepad-ai/device-eval-config.json")
parser.add_argument("--speech-defines", help="Optional synthetic PCM16 base64/expected-text JSON")
arguments = parser.parse_args()
output = Path(arguments.output)
output.parent.mkdir(parents=True, exist_ok=True)
config = {"LOCAL_AI_EVAL_DATASET": json.dumps(commands)}
if arguments.speech_defines:
    speech = json.loads(Path(arguments.speech_defines).read_text())
    for key in ("WHISTLE_PCM16_BASE64", "WHISTLE_EXPECTED_TEXT"):
        config[key] = speech[key]
output.write_text(json.dumps(config))
print(output)
