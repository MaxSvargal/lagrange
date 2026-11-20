defmodule Mix.Tasks.Lagrange.Observe.Agent do
  use Boundary, classify_to: Lagrange.Observability
  @shortdoc "Reports this machine's load and gate events to the platform"
  @moduledoc """
  Runs the machine's agent (`observability/FR-016`) until stopped:

      LAGRANGE_OBSERVE_TOKEN=... mix lagrange.observe.agent --to https://platform/observe/v1

  The token is read from `LAGRANGE_OBSERVE_TOKEN` only, never from argv.
  `--filesystem PATH` (repeatable, `/` by default), `--interval SECONDS`
  (10), `--events FILE` (repeatable, one per repository; the current
  repository's `gatehouse/events.jsonl` by default) and `--state DIR` (`$XDG_STATE_HOME/lagrange/observe`).
  `--launchd` prints a LaunchAgent for macOS instead of running.
  """
  use Mix.Task

  @switches [
    to: :string,
    filesystem: :keep,
    interval: :integer,
    events: :keep,
    state: :string,
    launchd: :boolean
  ]

  @impl Mix.Task
  def run(argv) do
    Mix.ensure_application!(:os_mon)
    Mix.Task.run("app.config")

    if "--launchd" in argv do
      {opts, _rest} = OptionParser.parse!(argv, strict: @switches)
      opts[:to] || Mix.raise("--to URL is required")
      Mix.shell().info(launchd(opts[:state] || state_dir(), argv))
    else
      {:error, message} = Lagrange.Observability.Agent.main(argv)
      Mix.raise(message)
    end
  end

  defp state_dir do
    base = System.get_env("XDG_STATE_HOME") || Path.expand("~/.local/state")
    Path.join([base, "lagrange", "observe"])
  end

  defp launchd(state, argv) do
    command =
      ["exec", "mix", "lagrange.observe.agent" | argv -- ["--launchd"]]
      |> Enum.map_join(" ", &quote_sh/1)

    """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
      <key>Label</key><string>dev.lagrange.observe</string>
      <key>WorkingDirectory</key><string>#{xml(File.cwd!())}</string>
      <key>ProgramArguments</key>
      <array>
        <string>/bin/sh</string>
        <string>-c</string>
        <string>#{xml("LAGRANGE_OBSERVE_TOKEN=\"$(cat #{quote_sh(Path.join(state, "token"))})\" #{command}")}</string>
      </array>
      <key>RunAtLoad</key><true/>
      <key>KeepAlive</key><true/>
    </dict>
    </plist>
    """
  end

  defp quote_sh(text), do: "'" <> String.replace(text, "'", ~S('\'')) <> "'"

  defp xml(text) do
    text
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
  end
end
