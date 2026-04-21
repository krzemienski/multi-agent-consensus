# Streaming Audit Example

This example demonstrates how the consensus framework caught a P2 bug in ILS iOS's streaming chat implementation — a bug that a single-agent review explicitly approved.

## The Bug

In `ChatViewModel.swift`, two root causes produced visible text duplication:

1. **Append vs Assignment** (Line 926): `message.text += textBlock.text` appended content that was already accumulated. The assistant event is authoritative — it should be assignment (`=`), not append (`+=`).

2. **Index Reset** (Stream-end handler): `self.lastProcessedMessageIndex = 0` replayed the entire SSE message buffer on the next observation cycle.

Result: "Four" rendered as "Four.Four." during streaming.

## How Consensus Caught It

- **Alpha** (code specialist): Read the implementation line by line. Flagged Line 926: "appends the content delta AND sets the full accumulated text. The assistant event is authoritative; this should be assignment, not append."

- **Bravo** (functional specialist): Ran the app and verified responses rendered incorrectly during streaming. Confirmed the fix by verifying "Four." and "Six." rendered correctly.

- **Lead** (architecture specialist): Cross-checked that both SDK and CLI execution paths used the same corrected handler. Verified `lastProcessedMessageIndex` was correctly preserved.

## Running This Example

Via the plugin (CC v2.1.116+, dev-mode):

```bash
claude -p --plugin-dir /path/to/multi-agent-consensus \
  "/consensus-run --target ./examples/streaming-audit --phases audit,verify"
```

Via the Python CLI (pipx users):

```bash
consensus run --target ./your-streaming-project --config examples/streaming-audit/config.yaml
```

## How to Validate

This directory ships a **broken-by-design** `ChatViewModel.swift` so the
consensus pipeline can be dogfooded end-to-end. A correct run must:

1. **Audit phase FAILs** unanimously.
   - Alpha's findings cite `ChatViewModel.swift` and the `+=` operator. In
     this sample the bug lives around `handleAssistantMessage` (line ~103);
     in the historical ILS iOS codebase it was line 926.
   - Bravo or Lead additionally flags the `lastProcessedMessageIndex = 0`
     reset inside `handleStreamEnd`.
2. **Apply the fix.** Copy `ChatViewModel.swift.fixed` over
   `ChatViewModel.swift` — the `.fixed` file is a human reference and is
   NOT loaded by the sample.
3. **Re-run.** Gate 2 (fix cycle 1) produces three unanimous PASS votes.
4. **Verify phase** runs and passes unanimously.
5. **Final state** shows `status: complete`.

If Alpha PASSes on the broken sample, the answer is to fix the REAL prompt
interpolation or the REAL agent system prompt — not the sample. See
`plans/260420-1317-mac-plugin-conversion/functional-validation-plan.md`.

## Key Lesson

The `+=` operator was right there on line 926. It looked correct because the pattern — accumulate text in a streaming handler — should use append. The bug was that this particular text was already accumulated. You need independent fresh perspectives to see what pattern matching misses.
