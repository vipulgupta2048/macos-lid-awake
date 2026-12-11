import { LaunchProps } from "@raycast/api";
import { runCommand } from "./lib";

export default async function Command(props: LaunchProps<{ arguments: { duration?: string } }>) {
  await runCommand(["auto", props.arguments.duration?.trim() ?? ""]);
}
