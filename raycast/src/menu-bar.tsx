import { Color, Icon, MenuBarExtra, open, openExtensionPreferences } from "@raycast/api";
import { homedir } from "node:os";
import { useEffect, useState } from "react";
import { describe, getStatus, isInstalled, REPO, run, Status } from "./lib";

const LOG = `${homedir()}/.local/state/lid-awake/lid-awake.log`;
const CONFIG = `${homedir()}/.config/lid-awake/config`;

export default function Command() {
  const [status, setStatus] = useState<Status>();
  const [error, setError] = useState<string>();
  const [loading, setLoading] = useState(true);

  async function load() {
    try {
      setStatus(await getStatus());
      setError(undefined);
    } catch (e) {
      setError((e as Error).message);
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    if (isInstalled()) load();
    else {
      setError("not installed");
      setLoading(false);
    }
  }, []);

  async function act(args: string[]) {
    setLoading(true);
    try {
      await run(args);
    } catch (e) {
      setError((e as Error).message);
    }
    await load();
  }

  if (error || !status) {
    return (
      <MenuBarExtra icon={Icon.Moon} tooltip="Lid Awake" isLoading={loading}>
        {!loading && (
          <MenuBarExtra.Item
            title={error === "not installed" ? "lid-awake isn't installed" : "Couldn't read status"}
            subtitle={error === "not installed" ? undefined : error}
            icon={Icon.Warning}
          />
        )}
        <MenuBarExtra.Item title="Open Install Guide" icon={Icon.Book} onAction={() => open(`${REPO}#quick-start`)} />
      </MenuBarExtra>
    );
  }

  const icon = status.stuck
    ? { source: Icon.Warning, tintColor: Color.Orange }
    : !status.on
      ? Icon.Moon
      : status.mode === "auto"
        ? { source: Icon.Terminal, tintColor: status.agents ? Color.Green : Color.SecondaryText }
        : { source: Icon.MugSteam, tintColor: Color.Yellow };
  const title = status.on && status.deadline > 0 ? describe(status).split(" · ").pop()?.replace(" left", "") : undefined;
  const batteryIcon = status.charging ? Icon.BatteryCharging : Icon.Battery;

  return (
    <MenuBarExtra icon={icon} title={title} tooltip={`Lid Awake: ${describe(status)}`} isLoading={loading}>
      <MenuBarExtra.Section title="Lid Awake">
        <MenuBarExtra.Item title={describe(status)} icon={status.on ? Icon.CircleFilled : Icon.Circle} />
        <MenuBarExtra.Item
          title={`Battery ${status.battery}%`}
          subtitle={status.charging ? "charging" : `turns off at ${status.floor}%`}
          icon={batteryIcon}
        />
      </MenuBarExtra.Section>

      <MenuBarExtra.Section title="Keep awake">
        <MenuBarExtra.Item title="While Agents Work" icon={Icon.Terminal} onAction={() => act(["auto"])} />
        <MenuBarExtra.Submenu title="Always, for…" icon={Icon.MugSteam}>
          <MenuBarExtra.Item title="30 Minutes" onAction={() => act(["on", "30m"])} />
          <MenuBarExtra.Item title="1 Hour" onAction={() => act(["on", "1h"])} />
          <MenuBarExtra.Item title="2 Hours" onAction={() => act(["on", "2h"])} />
          <MenuBarExtra.Item title="4 Hours" onAction={() => act(["on", "4h"])} />
          <MenuBarExtra.Item title="Until I Turn It Off" onAction={() => act(["on"])} />
        </MenuBarExtra.Submenu>
        {(status.on || status.stuck) && (
          <MenuBarExtra.Item title="Allow Sleep" icon={Icon.Moon} onAction={() => act(["off"])} />
        )}
      </MenuBarExtra.Section>

      <MenuBarExtra.Section>
        <MenuBarExtra.Item title="Settings…" icon={Icon.Gear} onAction={() => open(CONFIG)} />
        <MenuBarExtra.Item title="Open Log" icon={Icon.Document} onAction={() => open(LOG)} />
        <MenuBarExtra.Item title="Extension Preferences" icon={Icon.Cog} onAction={openExtensionPreferences} />
      </MenuBarExtra.Section>
    </MenuBarExtra>
  );
}
