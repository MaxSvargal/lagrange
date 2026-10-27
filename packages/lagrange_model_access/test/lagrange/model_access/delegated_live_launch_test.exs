defmodule Lagrange.ModelAccess.DelegatedLiveLaunchTest do
  @moduledoc """
  The real CLI, launched through the real options, confined, from a per-tenant
  home (028 `FR-014`, `FR-017`, `FR-023`).

  ## ⚠️ Why this exists when `DelegatedTenantHomeTest` already passes

  That file asserts what the options *say*. This one asserts that a process
  starts and speaks. The difference is not academic: **every confined launch was
  broken for want of `:cd`**, and the options list looked perfect throughout.
  The failure was `error: An unknown error occurred (Unexpected)`, exit 1, zero
  bytes -- a message that names nothing, reached because the child could not
  read its own working directory. No assertion over a keyword list finds that.

  ## Excluded by default, and what that costs

  Tagged `:integration_cli`. It needs the binary, a credential and a network,
  and the CLI stalls before its first byte in clusters (`test_helper.exs`).
  So the suite's green does **not** include this, and that is stated rather
  than hidden.

  ## ⚠️ It skips rather than fails without a credential -- deliberately

  A credential is an input this repository must not contain. Skipping keeps the
  distinction between "the launch path is broken" and "this machine was not
  given a key", which is exactly the distinction `FR-003` says must survive.
  """
  use ExUnit.Case, async: true
  use Lagrange.ModelAccess.TestSupport.DelegatedCliCase

  @moduletag :integration_cli
  # Generous, because the measured stall blocks until killed. A run that trips
  # this is reported as what it is rather than being retried into a green.
  @moduletag timeout: 180_000

  alias Lagrange.ModelAccess.Cli.Launch
  alias Lagrange.ModelAccess.Cli.Args

  setup do
    credential =
      Enum.find_value(["CLAUDE_CODE_OAUTH_TOKEN"], fn name ->
        case System.get_env(name) do
          value when is_binary(value) and value != "" -> {name, value}
          _ -> nil
        end
      end)

    if is_nil(credential) do
      {:ok, skip: "no CLAUDE_CODE_OAUTH_TOKEN in this env"}
    else
      {:ok, credential: credential}
    end
  end

  @tag subject: "Lagrange.ModelAccess.Cli.Events/confined-launch-per-tenant-home"
  test "a confined launch from a per-tenant home streams a whole assistant turn", ctx do
    if reason = ctx[:skip] do
      IO.puts("\n  skipped: #{reason}")
    else
      # ⚠️ `:max_turns` belongs to `invocation_args/2`, not to `port_options/3`.
      #
      # So this test could never have reached the binary it exists to exercise,
      # and nothing said so because `@moduletag :integration_cli` excludes it —
      # readiness ask 2's only live verification, never once run.
      # ⚠️ `:prompt` reaches `port_options/3`, and it is the whole launch. The
      # prompt left the argument list in `93559bc2` -- `invocation_args/2` now
      # ends at `-p` and the text is delivered on stdin through
      # `redirect_stdin/4` -- and this test was not updated with it, so the
      # child was launched with `--print` and an EMPTY stdin. MEASURED
      # 2026-09-18 on the live tier: `Error: Input must be provided either
      # through stdin or as a prompt argument when using --print`, exit 1, on
      # both tests in this module. The same shape as the comment above it: a
      # live verification that could never reach what it verifies.
      #
      # The child reads stream-JSON input, so the file
      # holds the prompt as one `user` message, and its EOF ends the turn.
      prompt = "reply with the single word ok"
      opts = with_storage([env: [ctx.credential], prompt: user_message(prompt)], ctx)

      args = Args.invocation_args(prompt, tools: [], max_turns: 1)

      port_opts = Launch.port_options(Lagrange.ModelAccess.Cli.Provenance.command(), args, opts)
      port = Port.open({:spawn_executable, Launch.wrapper_path()}, port_opts)

      {status, out} = collect(port, [], 0)

      assert status == 0, """
      The confined launch did not exit cleanly. Captured:

      #{String.slice(out, 0, 2000)}
      """

      # ⚠️ Asserted on bytes, not on exit status. `FR-023a`: a confined launch
      # that exits zero having produced nothing is the measured failure mode
      # this whole line of work exists to make impossible to mistake for success.
      refute out == "", """
      Exit 0 with an empty stream. That is the shape 028 research V2 measured
      under the old profile, and it is a failure however the status reads.
      """

      events =
        out
        |> String.split("\n", trim: true)
        |> Enum.flat_map(fn line ->
          case Lagrange.ModelAccess.Cli.Events.parse_event(line) do
            {:ok, event} -> [event]
            _ -> []
          end
        end)

      init = Enum.find(events, &match?(%{"type" => "system", "subtype" => "init"}, &1))
      assert init, "no system/init event; the CLI never reported what it started with"

      # `FR-014`. The operator's own machine has a connected third-party MCP
      # server and 96 slash commands; a tenant's run must see neither.
      assert init["mcp_servers"] == [], """
      The child started MCP servers. Either the per-tenant home leaked, or the
      pins in `pinned_config_args/1` stopped being emitted.
      """

      result = Enum.find(events, &Lagrange.ModelAccess.Cli.Events.result_event?/1)
      assert result, "no terminal result event"

      case Lagrange.ModelAccess.Cli.Events.classify_result(result) do
        {{:ok, :success}, _harness} -> :ok
        {{:capped, _}, _harness} -> :ok
        other -> flunk("the run did not succeed: #{inspect(other)}\n\n#{result["result"]}")
      end
    end
  end

  # `model-access/FR-016/S2`. ⚠️ The test above cannot catch what this catches:
  # it runs with `tools: []`, and a run that makes no tool call never touches
  # the scratch base at all.
  #
  # That is the worst shape available: the run looks healthy and does no work.
  # Only a live tool call under a real profile shows it.
  @tag subject: "Lagrange.ModelAccess.Cli.Events/confined-tool-call-reaches-scratch"
  test "a confined tool call reaches its scratch rather than a denied path", ctx do
    if reason = ctx[:skip] do
      IO.puts("\n  skipped: #{reason}")
    else
      # See the launch test above on why `:prompt` is passed to
      # `port_options/3`: the prompt is delivered on stdin, not on argv.
      prompt =
        "Run the shell command `echo axonn-scratch-ok` and reply with nothing but its output."

      opts = with_storage([env: [ctx.credential], prompt: user_message(prompt)], ctx)

      args = Args.invocation_args(prompt, tools: ["Bash"], max_turns: 4)

      port_opts = Launch.port_options(Lagrange.ModelAccess.Cli.Provenance.command(), args, opts)
      port = Port.open({:spawn_executable, Launch.wrapper_path()}, port_opts)

      {status, out} = collect(port, [], 0)

      # ⚠️ Asserted BEFORE the exit status, because it is the specific diagnosis
      # and the status is the generic one. Without `CLAUDE_CODE_TMPDIR` this is
      # what the stream carries, and an exit-status assertion alone would report
      # it as "the run failed".
      refute out =~ "operation not permitted", """
      A path the confinement profile denies reached a tool call:

      #{out |> String.split("\n", trim: true) |> Enum.filter(&(&1 =~ "operation not permitted")) |> Enum.take(3) |> Enum.join("\n") |> String.slice(0, 1200)}

      ⚠️ The fix is relocation, never a grant. `pinned_env/1` names
      `CLAUDE_CODE_TMPDIR` inside the per-tenant home; if the denied path is not
      under it, the harness derives that path from something else -- record it
      and stop, per `model-access/FR-016`.
      """

      assert status == 0, """
      The confined launch did not exit cleanly. Captured:

      #{String.slice(out, 0, 2000)}
      """

      events =
        out
        |> String.split("\n", trim: true)
        |> Enum.flat_map(fn line ->
          case Lagrange.ModelAccess.Cli.Events.parse_event(line) do
            {:ok, event} -> [event]
            _ -> []
          end
        end)

      # `refute out =~ ...` passes on a run that never called a tool.
      assert Enum.any?(events, fn event ->
               event
               |> inspect(limit: :infinity, printable_limit: :infinity)
               |> String.contains?("tool_use")
             end),
             """
             The run made no tool call, so the denial assertion above proved
             nothing. Re-run; if it repeats, the prompt no longer compels a
             shell call and the case needs a stronger one.
             """

      assert out =~ "axonn-scratch-ok", """
      The tool call did not produce its output. The run reached a terminal
      event without the shell command's result, which is the silent shape
      `FR-016` describes: healthy-looking run, no work done.
      """

      result = Enum.find(events, &Lagrange.ModelAccess.Cli.Events.result_event?/1)
      assert result, "no terminal result event"

      case Lagrange.ModelAccess.Cli.Events.classify_result(result) do
        {{:ok, :success}, _harness} -> :ok
        {{:capped, _}, _harness} -> :ok
        other -> flunk("the run did not succeed: #{inspect(other)}\n\n#{result["result"]}")
      end
    end
  end

  defp collect(port, acc, received) do
    receive do
      {^port, {:data, data}} ->
        Lagrange.ModelAccess.Cli.Events.acknowledge(port, byte_size(data))
        collect(port, [data | acc], received + byte_size(data))

      {^port, {:exit_status, status}} ->
        {status, acc |> Enum.reverse() |> IO.iodata_to_binary()}
    after
      150_000 ->
        Launch.terminate(port)

        flunk("""
        The launch produced no terminal event within 150s (#{received} bytes seen).

        This is `FR-017`'s stall, and it is expected to happen sometimes: 14 of
        67 strictly sequential launches on this host stalled, in clusters of
        3 to 6, under a per-tenant home with MCP pinned off. It blocks at the
        CLI's own `[STARTUP] Loading MCP configs...` line holding two open HTTPS
        connections that never answer. Re-run before treating it as a regression
        in this module.
        """)
    end
  end

  defp user_message(prompt) do
    Jason.encode!(
      Jason.OrderedObject.new([
        {"type", "user"},
        {"message", Jason.OrderedObject.new([{"role", "user"}, {"content", prompt}])}
      ])
    ) <> "\n"
  end
end
