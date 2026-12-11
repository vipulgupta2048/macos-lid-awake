import { Action, ActionPanel, Color, Icon, open, showHUD, Widget } from "@raycast/api";
import { homedir } from "node:os";
import { useEffect, useState } from "react";
import { getStatus, human, isInstalled, REPO, run, Status } from "../lib";

const LOG = `${homedir()}/.local/state/lid-awake/lid-awake.log`;
const CONFIG = `${homedir()}/.config/lid-awake/config`;
const HEAT: Record<string, { label: string; color: Color }> = {
  nominal: { label: "Cool", color: Color.Green },
  fair: { label: "Warm", color: Color.Yellow },
  serious: { label: "Hot", color: Color.Orange },
  critical: { label: "Critical", color: Color.Red },
};

export default function LidAwakeWidget() {
  const [status, setStatus] = useState<Status>();
  const [error, setError] = useState<string>();
  const [loading, setLoading] = useState(true);

  async function load() {
    if (!isInstalled()) {
      setError("lid-awake isn't installed");
      setLoading(false);
      return;
    }
    try {
      setStatus(await getStatus());
      setError(undefined);
    } catch (e) {
      setError((e as Error).message);
    } finally {
      setLoading(false);
    }
  }

  // Refresh every 5 s while the card is on screen; Raycast refreshes it every minute when hidden.
  useEffect(() => {
    load();
    const timer = setInterval(load, 5_000);
    return () => clearInterval(timer);
  }, []);

  async function act(args: string[], hud: string) {
    try {
      await run(args);
      await showHUD(hud);
    } catch (e) {
      await showHUD(`Lid Awake: ${(e as Error).message.split("\n").pop()}`);
    }
    await load();
  }

  const actions = (
    <ActionPanel>
      {status?.on || status?.stuck ? (
        <Action title="Allow Sleep" icon={Icon.Moon} onAction={() => act(["off"], "😴 Normal sleep restored")} />
      ) : (
        <Action
          title="Keep Awake for Agents"
          icon={Icon.Terminal}
          onAction={() => act(["auto"], "🤖 Awake while agents work")}
        />
      )}
      {status?.on && status.mode !== "auto" && (
        <Action
          title="Switch to Agent Mode"
          icon={Icon.Terminal}
          onAction={() => act(["auto"], "🤖 Awake while agents work")}
        />
      )}
      <ActionPanel.Submenu title="Keep Awake for…" icon={Icon.MugSteam}>
        <Action title="30 Minutes" onAction={() => act(["on", "30m"], "☕️ Awake for 30 minutes")} />
        <Action title="1 Hour" onAction={() => act(["on", "1h"], "☕️ Awake for 1 hour")} />
        <Action title="2 Hours" onAction={() => act(["on", "2h"], "☕️ Awake for 2 hours")} />
        <Action title="4 Hours" onAction={() => act(["on", "4h"], "☕️ Awake for 4 hours")} />
        <Action title="Until I Turn It Off" onAction={() => act(["on"], "☕️ Awake until you turn it off")} />
      </ActionPanel.Submenu>
      <Action title="Open Settings" icon={Icon.Gear} onAction={() => open(CONFIG)} />
      <Action title="Open Log" icon={Icon.Document} onAction={() => open(LOG)} />
    </ActionPanel>
  );

  if (error || !status) {
    return (
      <Widget.Stats isLoading={loading} actions={actions}>
        <Widget.EmptyState
          title={error ?? "Lid Awake"}
          subtitle={error ? "Install it from github.com/vipulgupta2048/macos-lid-awake" : "Loading…"}
        />
      </Widget.Stats>
    );
  }

  const s = status;
  const now = Math.floor(Date.now() / 1000);

  // 1. Mode
  const mode = s.stuck
    ? { value: "Stuck", color: Color.Orange, title: "sleep disabled, run Allow Sleep" }
    : !s.on
      ? { value: "Off", color: Color.SecondaryText, title: "normal sleep" }
      : s.mode === "auto"
        ? { value: "Agents", color: s.awake ? Color.Green : Color.SecondaryText, title: s.awake ? "keeping awake" : "idle, can sleep" }
        : { value: "On", color: Color.Yellow, title: s.lidClosed ? "lid closed, awake" : "lid close won't sleep" };

  // 2. Agents
  const working = s.agents ? s.agents.split(" ") : [];
  const agents =
    s.on && s.mode === "auto"
      ? {
          value: String(working.length),
          title: working.length ? `working: ${working.join(", ")}` : `working of ${s.agentsPresent} running`,
          color: working.length ? Color.Green : Color.SecondaryText,
        }
      : { value: "–", title: "agents (agent mode off)", color: Color.SecondaryText };

  // 3. Time
  const total = s.deadline > 0 && s.started > 0 ? s.deadline - s.started : 0;
  const time = !s.on
    ? { value: "–", title: "time left", fraction: undefined }
    : s.deadline > 0
      ? { value: human(s.secondsLeft), title: "left", fraction: total > 0 ? s.secondsLeft / total : undefined }
      : { value: s.started > 0 ? human(now - s.started) : "–", title: "on for, no timer", fraction: undefined };

  // 4. Battery
  const low = !s.charging && s.battery <= s.floor + 10;
  const battery = {
    value: `${s.battery}%`,
    title: s.charging ? "battery, charging" : `battery, off at ${s.floor}%`,
    fraction: s.battery / 100,
    color: s.charging ? Color.Green : low ? Color.Red : Color.PrimaryText,
  };

  // 5. Heat
  const heat = HEAT[s.thermal] ?? { label: "Unknown", color: Color.SecondaryText };

  return (
    <Widget.Stats isLoading={loading} actions={actions}>
      <Widget.Stats.Item id="mode" title={mode.title} value={mode.value} color={mode.color} actions={actions} />
      <Widget.Stats.Item
        id="agents"
        title={agents.title}
        value={agents.value}
        color={agents.color}
        tooltip={working.length ? working.join(", ") : undefined}
        actions={actions}
      />
      <Widget.Stats.Item
        id="time"
        title={time.title}
        value={time.value}
        fraction={time.fraction}
        color={Color.Purple}
        isStale={!s.on}
        actions={actions}
      />
      <Widget.Stats.Item id="battery" title={battery.title} value={battery.value} fraction={battery.fraction} color={battery.color} />
      <Widget.Stats.Item id="heat" title="heat" value={heat.label} color={heat.color} />
    </Widget.Stats>
  );
}
