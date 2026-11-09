defmodule Mix.Tasks.Gatehouse.Hooks.Check do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Fails naming each Bash hook that refuses a read-only command"
  @moduledoc """
  Runs each `PreToolUse` hook a Claude Code session in this project runs on
  a `Bash` call, from the project's and the user's settings and the enabled
  plugins, over read-only commands that name each `readonly:` path and each
  write verb inside a longer word, 10 s each (`verification/FR-1052`). It
  fails naming each hook and the command it refuses; passing, it lists the
  hooks and the commands it ran. `docs/agents/conventions.md` holds the
  workarounds for a hook it names.

      mix gatehouse.hooks.check
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.HooksCheck

  @impl Mix.Task
  def run(_argv) do
    case HooksCheck.run(Gatehouse.Config.root()) do
      {:ok, report} ->
        Mix.shell().info(HooksCheck.describe(report))

      {:error, findings} ->
        Mix.raise(
          "hooks check: #{length(findings)} refusals of read-only commands\n" <>
            Enum.map_join(findings, "\n", &("  " <> HooksCheck.describe(&1)))
        )
    end
  end
end
