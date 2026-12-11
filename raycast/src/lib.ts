import {
  getPreferenceValues,
  launchCommand,
  LaunchType,
  open,
  showHUD,
  showToast,
  Toast,
} from "@raycast/api";
import { execFile } from "node:child_process";
import { existsSync } from "node:fs";
import { homedir } from "node:os";

export const REPO = "https://github.com/vipulgupta2048/macos-lid-awake";

export type Status = {
  on: boolean;
  stuck: boolean;
  mode: "" | "manual" | "auto";
  awake: boolean;
  agents: string;
  agentsPresent: number;
  started: number;
  deadline: number;
  secondsLeft: number;
  battery: number;
  charging: boolean;
  floor: number;
  thermal: "nominal" | "fair" | "serious" | "critical" | "unknown";
  lidClosed: boolean;
};

export function cliPath(): string {
  const { cliPath } = getPreferenceValues<{ cliPath?: string }>();
  return (cliPath || "~/.local/bin/lid-awake").replace(/^~(?=\/|$)/, homedir());
}

export function isInstalled(): boolean {
  return existsSync(cliPath());
}

export function run(args: string[]): Promise<string> {
  return new Promise((resolve, reject) => {
    execFile(
      cliPath(),
      args,
      { timeout: 30_000, env: { ...process.env, PATH: "/usr/bin:/bin:/usr/sbin:/sbin" } },
      (error, stdout, stderr) => {
        const out = `${stdout}${stderr}`.trim();
        if (error) reject(new Error(out || error.message));
        else resolve(out);
      },
    );
  });
}

export async function getStatus(): Promise<Status> {
  return JSON.parse(await run(["status", "--json"])) as Status;
}

export async function showNotInstalled() {
  await showToast({
    style: Toast.Style.Failure,
    title: "lid-awake isn't installed",
    message: "Run install.sh from the repo first",
    primaryAction: { title: "Open Install Guide", onAction: () => open(`${REPO}#quick-start`) },
  });
}

/** Runs a lid-awake command, shows its last line as a HUD and refreshes the menu bar. */
export async function runCommand(args: string[]) {
  if (!isInstalled()) return showNotInstalled();
  try {
    const out = await run(args.filter(Boolean));
    await refreshMenuBar();
    await showHUD(out.split("\n").pop() ?? "Done");
  } catch (error) {
    await showToast({ style: Toast.Style.Failure, title: "Lid Awake", message: (error as Error).message });
  }
}

export async function refreshMenuBar() {
  try {
    await launchCommand({ name: "menu-bar", type: LaunchType.Background });
  } catch {
    // menu bar command not enabled: nothing to refresh
  }
}

export function human(seconds: number): string {
  if (seconds < 60) return "<1m";
  const h = Math.floor(seconds / 3600);
  const m = Math.floor((seconds % 3600) / 60);
  return h > 0 ? `${h}h ${String(m).padStart(2, "0")}m` : `${m}m`;
}

/** One-line description, e.g. "Working: claude, codex · 1h 20m left". */
export function describe(s: Status): string {
  if (s.stuck) return "Sleep is disabled but nothing is watching it";
  if (!s.on) return "Off: normal sleep";
  let line =
    s.mode === "auto"
      ? s.agents
        ? `Working: ${s.agents.split(" ").join(", ")}`
        : s.awake
          ? "Waiting for agents to finish"
          : "Agents idle: Mac can sleep"
      : "Awake with the lid closed";
  if (s.deadline > 0) line += ` · ${human(s.secondsLeft)} left`;
  return line;
}
