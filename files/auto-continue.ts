import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

// When a response is cut off (stopReason "length"), compact the context
// and tell the model to carry on. Gives up after 3 consecutive attempts.
export default function (pi: ExtensionAPI) {
  let truncated = false;
  let attempts = 0;

  pi.on("agent_end", async (event) => {
    const last = [...(event.messages ?? [])].reverse().find((m: any) => m.role === "assistant") as any;
    if (!last) return;
    if (last.stopReason === "length") truncated = true;
    else { truncated = false; attempts = 0; }
  });

  pi.on("agent_settled", async (event, ctx) => {
    if (!truncated || event.aborted) return;
    truncated = false;
    if (attempts >= 3) {
      ctx.ui.notify("auto-continue: still truncating after 3 tries, stopping", "warning");
      attempts = 0;
      return;
    }
    attempts++;
    ctx.ui.notify(`auto-continue: response truncated, compacting and resuming (${attempts}/3)`, "info");
    ctx.compact({
      customInstructions: "Keep the task goal, files changed so far, and the exact step in progress.",
      onComplete: () => pi.sendUserMessage(
        "Your previous response was cut off because the context was full. It has been compacted. " +
        "Re-read MAP.md and PLAN.md if they exist, then continue exactly where you stopped. Write or edit large files in chunks of under 200 lines, " +
        "and keep your thinking short."),
      onError: (e) => {
        // Nothing to compact (or compaction failed): resume anyway; Pi re-checks
        // context before the next prompt and compacts then if needed.
        ctx.ui.notify(`auto-continue: compaction skipped (${e.message}), resuming anyway`, "warning");
        pi.sendUserMessage("Your previous response was cut off. Re-read MAP.md and PLAN.md if they exist, then continue exactly where you stopped. " +
          "Make one small edit per tool call (under 100 lines) and keep your thinking very short.");
      },
    });
  });
}
