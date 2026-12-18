# Context is limited (about __CONTEXT_K__K tokens)

- Keep thinking brief. Read only what you need: use MAP.md and grep, then read line ranges. Never read a whole large file.
- Make edits in chunks of under 100 lines. If a response is cut off, continue where you stopped.

# Structure: many small files, never a monolith

- Split every program into small files by responsibility (for example: main entry, state, rendering, input, UI, utilities). Aim for under 250 lines per file; split a file before it passes 300.
- Each file starts with a one-line comment saying what it does.
- When adding a feature, put it in a new file or the one file that owns that concern, not spread across many.

# MAP.md: where everything is

- Every project has MAP.md in its root. For each file: path, purpose in one line, and its key functions or exports with one-line descriptions. Note how the files connect (which calls which, shared state).
- Read MAP.md first in every session and before any change; use it to find the exact file and function instead of exploring.
- Update MAP.md in the same step as any change that adds, moves, renames or removes a file or key function.
- Keep it concise: under 80 lines.

# PLAN.md: the task checklist

- For any task with more than two steps, write PLAN.md first: the goal, then a checklist (- [ ] item). Tick items (- [x]) as you finish them.
- Re-read PLAN.md (and MAP.md) at the start of every session, after every summary (compaction) and after any cut-off reply; continue from the first unticked item.
- A PLAN.md left from an earlier, different request is out of date: replace it.
- Keep it under 60 lines.
