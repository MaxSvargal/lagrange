defmodule Gatehouse.OpenSpec.ClaudePlugin.OpeningHookTest do
  @moduledoc """
  The SessionStart hook prepares the orchestrator's opening block in the
  background only for a session started as the orchestrator
  (`coding-loop/FR-704`). The checkout is prepared already, so the hook
  runs only the stubbed `mix gatehouse.githooks` and, for the orchestrator,
  the stubbed `mix lagrange.loop brief`.
  """
  use ExUnit.Case, async: true

  @script Path.expand("../../priv/claude_plugin/scripts/session-start.sh", __DIR__)

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "mix"), """
    #!/usr/bin/env bash
    echo "${MIX_ENV:-} $*" >> "#{dir}/mix.log"
    [ "$1" = lagrange.loop ] && echo '{"state_hash":"h1"}' && echo started > "#{dir}/brief.fifo"
    exit 0
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)

    checkout = Path.join(dir, "repo")
    File.mkdir_p!(Path.join(checkout, "deps"))
    File.mkdir_p!(Path.join(checkout, "_build"))
    File.write!(Path.join(checkout, ".gatehouse.exs"), "[]\n")
    File.write!(Path.join(checkout, "mix.lock"), "%{}\n")
    lock = :crypto.hash(:sha256, "%{}\n") |> Base.encode16(case: :lower)
    File.write!(Path.join(checkout, "_build/gatehouse_prepared"), lock <> " test\n")

    fifo = Path.join(dir, "brief.fifo")
    {_, 0} = System.cmd("mkfifo", [fifo])

    {:ok, bin: bin, checkout: checkout, log: Path.join(dir, "mix.log"), fifo: fifo}
  end

  defp start(ctx, input, env \\ []) do
    file = Path.join(ctx.tmp_dir, "input.json")

    File.write!(
      file,
      JSON.encode!(Map.merge(%{hook_event_name: "SessionStart", cwd: ctx.checkout}, input))
    )

    {_, 0} =
      System.cmd("bash", ["-c", ~s("$0" < "$1"), @script, file],
        env:
          [
            {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
            {"CLAUDE_PROJECT_DIR", ctx.checkout},
            {"LAGRANGE_ROLE", nil},
            {"MIX_ENV", nil}
          ] ++ env
      )

    Path.join(ctx.checkout, "_build/lagrange_opening.json")
  end

  # Opened read-write, the pipe never blocks the test; the stub's write
  # waits for this reader, so its line is never lost.
  defp started(fifo),
    do: System.cmd("bash", ["-c", ~s(exec 3<>"$0"; read -t 30 -r line <&3 && echo "$line"), fifo])

  defp briefs(log) do
    case File.read(log) do
      {:ok, text} -> text |> String.split("\n") |> Enum.filter(&(&1 =~ "lagrange.loop"))
      {:error, :enoent} -> []
    end
  end

  @tag scenario: "coding-loop/FR-704/S2"
  test "a lane session prepares nothing", ctx do
    start(ctx, %{agent_type: "lane"})
    start(ctx, %{}, [{"LAGRANGE_ROLE", "orchestrator"}])

    assert started(ctx.fifo) == {"started\n", 0}

    assert briefs(ctx.log) == [
             "dev lagrange.loop brief --orchestrator --opening --json --read-only"
           ]
  end

  test "the orchestrator agent prepares the opening without LAGRANGE_ROLE", ctx do
    start(ctx, %{agent_type: "gatehouse-openspec:lagrange-orchestrator"})

    assert started(ctx.fifo) == {"started\n", 0}

    assert briefs(ctx.log) == [
             "dev lagrange.loop brief --orchestrator --opening --json --read-only"
           ]
  end

  test "the opening reads the session's own environment, never the gates' test store", ctx do
    start(ctx, %{}, [{"LAGRANGE_ROLE", "orchestrator"}, {"MIX_ENV", "prod"}])

    assert started(ctx.fifo) == {"started\n", 0}

    assert briefs(ctx.log) == [
             "prod lagrange.loop brief --orchestrator --opening --json --read-only"
           ]
  end
end
