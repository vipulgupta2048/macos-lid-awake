import { runCommand } from "./lib";

export default async function Command() {
  await runCommand(["auto"]);
}
