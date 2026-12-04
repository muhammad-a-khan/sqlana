// agentgit-opencode-plugin __SQLN_PLUGIN_VERSION__
// Written by `sqln setup`, which replaces it with its own newer version; `sqln setup --remove-skill`
// removes it with the rest of sqln's OpenCode files.
// When an OpenCode conversation becomes idle, it hands that conversation's id and folder to sqln,
// which settles the finished turn and, in a folder that uploads by itself, uploads it. Nothing is
// read from the conversation here and nothing leaves this computer from this file. sqln runs
// detached, so OpenCode never waits for it; when sqln is not installed nothing happens.
import { spawn } from "node:child_process";

const SQLN = "__SQLN_EXE__";

function settle(session, directory) {
  if (typeof session !== "string" || !session || typeof directory !== "string" || !directory) return;
  try {
    const child = spawn(SQLN, ["hooks", "settle", "--runtime", "opencode"], {
      detached: true,
      stdio: ["pipe", "ignore", "ignore"],
    });
    child.on("error", () => {});
    child.stdin.on("error", () => {});
    child.stdin.end(JSON.stringify({ session_id: session, cwd: directory }));
    child.unref();
  } catch {}
}

const server = async ({ directory }) => ({
  event: async ({ event }) => {
    if (event?.type !== "session.idle") return;
    settle(event.properties?.sessionID, directory);
  },
});

const types = ["session.execution.succeeded", "session.execution.failed", "session.execution.interrupted"];
const seen = (globalThis[Symbol.for("agentgit.opencode.settled")] ??= new Set());

function setup(ctx) {
  const controller = new AbortController();
  async function listen() {
    for await (const event of ctx.event.subscribe({ types, signal: controller.signal })) {
      const session = event.data?.sessionID;
      if (!types.includes(event.type) || !session || !event.id || seen.has(event.id)) continue;
      let directory = event.location?.directory;
      if (!directory) {
        try {
          directory = (await ctx.session.get({ sessionID: session }))?.location?.directory;
        } catch {}
      }
      directory ||= ctx.location?.directory;
      if (!directory || seen.has(event.id)) continue;
      seen.add(event.id);
      if (seen.size > 4096) seen.delete(seen.values().next().value);
      settle(session, directory);
    }
  }
  void listen().catch((error) => {
    if (!controller.signal.aborted) console.error("sqln: OpenCode event subscription stopped", error?.name);
  });
  return () => controller.abort();
}

export default { id: "sqln", server, setup };
