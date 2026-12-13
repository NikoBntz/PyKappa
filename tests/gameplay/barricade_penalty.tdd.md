# Window Barricade Penalty TDD Evidence

## User journeys

- A wrong arrow in the first-window barricade keeps the miss feedback (flash, shake, error tone), resets the current plank, and drains the timer immediately.
- A miss that empties the timer ends the barricade as a loss.
- Correct arrows and non-arrow keys never apply the miss penalty.

## Test evidence

| Guarantee | Test | Result |
|---|---|---|
| Miss penalty comes from `gameplay_config` | `barricade_penalty_test.gd` | PASS |
| Wrong arrow subtracts the exact penalty and resets the plank | same | PASS |
| Correct arrow does not drain the timer | same | PASS |
| Non-arrow keys are ignored | same | PASS |
| Miss at zero remaining time finishes as a loss | same | PASS |
| No config falls back to `DEFAULT_MISS_PENALTY_SECONDS` | same | PASS |

## RED/GREEN

- RED: barricade had no config penalty field and no timer drain on a wrong arrow.
- GREEN: `godot --headless --path . --script tests/gameplay/barricade_penalty_test.gd` printed `Barricade penalty tests passed.` and exited 0.

## Coverage and known gaps

No coverage runner exists for these Godot `SceneTree` tests. The test uses a direct wrong-direction call to isolate timer math; the arrow-key mapping path is already exercised by the existing house encounter test. ObjectDB cleanup diagnostics remain at exit, consistent with the other suites.
