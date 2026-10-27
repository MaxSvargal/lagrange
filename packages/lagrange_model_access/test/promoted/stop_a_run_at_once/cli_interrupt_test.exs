defmodule Lagrange.Promoted.StopARunAtOnce.CliInterruptTest do
  @moduledoc """
  An invocation's input is a live channel (`model-access/FR-025`); it can be
  interrupted, ends with the harness's account, and is forced within a bound.

  ## ⚠️ The child is a shell script, and that is not a fake

  As in `Axonn.Engine.Roles.Model.Delegated.CliTest`: substituting the binary
  keeps the argv, the confinement, the muontrap wrapper, the stdin channel,
  the read loop and the metering under test. The script plays the harness's
  side of the stream-JSON protocol:

    * it refuses to run without `--input-format stream-json`, or with the
      instruction anywhere in its argv;
    * it reads the instruction as the first line on stdin, a `user` message;
    * on an `interrupt` control request it answers `control_response`, writes
      the interruption, and ends the turn with `result` /
      `error_during_execution` carrying usage;
    * it waits for stdin to close before it exits, as the real one does.

  `cli_interrupt_live_test.exs` grades the real harness.

  ## The wrong implementations this is written against

  - **A file launch**, with the instruction in a file on stdin and no stream
    flag. The script refuses, so S1 of FR-025 reads its refusal as the answer.
  - **A driver that never closes stdin.** The child waits forever, and FR-025/S2
    sees no answer before the no-output deadline.
  - **A stop that kills.** No `result` is carried, so FR-026/S1 finds none, and
    FR-026/S3 finds a gap on the ledger.
  - **A driver that waits for an answer that never comes.** FR-026/S2 bounds it.
  """
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.ModelAccess.TestSupport.Config, only: [put_config: 2]

  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.ModelAccess.Backend.DelegatedCli
  alias Lagrange.ModelAccess.Cli
  alias Lagrange.ModelAccess.Cli.Interruption
  alias Lagrange.ModelAccess.Cli.Invoke
  alias Lagrange.ModelAccess.TestSupport.Eventually
  alias Lagrange.ModelAccess.TestSupport.MeteringObserved
  alias Lagrange.Storage.Filesystem

  @moduletag :capture_log

  # Long enough that a launch that works never trips it, short enough that a
  # child left waiting fails here in seconds.
  @deadline 20_000

  setup do
    root =
      Path.join([
        System.tmp_dir!(),
        "stop-a-run-at-once",
        "root-#{System.unique_integer([:positive])}"
      ])

    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf(root) end)
    put_config(Filesystem, root: root)

    marker = "MARKER#{System.unique_integer([:positive])}"

    {:ok,
     marker: marker,
     instruction: "#{marker} design a home page",
     attribution: %{
       tenant_ref: Ash.UUID.generate(),
       run_ref: Ash.UUID.generate(),
       environment_ref: Ash.UUID.generate(),
       interaction_ref: "stage-#{System.unique_integer([:positive])}:execute"
     }}
  end

  describe "model-access/FR-025/S1 -- the instruction arrives as the first message" do
    @tag subject: "model-access/FR-025/S1"
    test "🔒 stream flags on the argv, the instruction on stdin and nowhere else", ctx do
      fake_cli!(answering_script(ctx.marker))

      assert {:ok, %{text: text}} = invoke(ctx)

      assert text == "ok", """
      The child refused the launch: #{text}

      It requires `--input-format stream-json` in its argv, the instruction as
      a `user` message on the first line of stdin, and no argument carrying
      the instruction.
      """
    end
  end

  describe "model-access/FR-025/S2 -- the channel closes after the terminal event" do
    @tag subject: "model-access/FR-025/S2"
    test "🔒 a child waiting for more input is let go once its turn is over", ctx do
      fake_cli!(answering_script(ctx.marker))

      started = System.monotonic_time(:millisecond)
      assert {:ok, %{text: "ok"}} = invoke(ctx)
      elapsed = System.monotonic_time(:millisecond) - started

      assert elapsed < div(@deadline, 2), """
      The turn took #{elapsed} ms. The child wrote its `result` at once and then
      waited for stdin to close. A driver that does not close it is answered
      only by the no-output deadline.
      """
    end
  end

  describe "model-access/FR-026/S1 -- an interrupt during a tool call ends the turn at once" do
    @tag subject: "model-access/FR-026/S1"
    test "🔒 the harness's interrupted result comes back, with usage", ctx do
      put_config(DelegatedCli, interrupt_grace_ms: 5_000, exit_grace_ms: 5_000)
      fake_cli!(interruptible_script(ctx.marker))

      task = start_invocation(ctx)
      assert_receive {:event, :tool_open}, 10_000, "the child never opened its tool call"

      started = System.monotonic_time(:millisecond)
      :ok = Cli.interrupt(task.pid)
      result = Task.await(task, 15_000)
      elapsed = System.monotonic_time(:millisecond) - started

      assert {:error, %Interruption{events: events}} = result

      assert elapsed < 2_000,
             "the interrupt took #{elapsed} ms to end a turn the harness ended at once"

      terminal = Wire.raw_result(events)

      assert terminal["subtype"] == "error_during_execution",
             "the harness's own terminal event was not carried back: #{inspect(terminal)}"

      assert terminal["usage"]["output_tokens"] == 7
    end
  end

  describe "model-access/FR-026/S2 -- a child that does not answer is ended by force" do
    @tag subject: "model-access/FR-026/S2"
    test "🔒 close, then kill, within the two graces", ctx do
      put_config(DelegatedCli, interrupt_grace_ms: 300, exit_grace_ms: 300)
      marker = long_marker()
      on_exit(fn -> reap(marker) end)
      fake_cli!(deaf_script(ctx.marker, marker))

      task = start_invocation(ctx)
      assert_receive {:event, :init}, 10_000, "the child never started"

      Eventually.value!(fn -> pids(marker) end, &(&1 != []), label: "the child's command to run")

      started = System.monotonic_time(:millisecond)
      :ok = Cli.interrupt(task.pid)
      result = Task.await(task, 15_000)
      elapsed = System.monotonic_time(:millisecond) - started

      assert {:error, %Interruption{events: events}} = result
      assert Wire.result(events) == nil
      assert elapsed < 300 + 300 + 2_500, "the forced end took #{elapsed} ms"

      Eventually.value!(fn -> pids(marker) end, &(&1 == []),
        timeout: 3_000,
        label: "nothing the child started to be running"
      )
    end
  end

  describe "model-access/FR-026/S3 -- an interrupted turn is on the ledger" do
    @tag subject: "model-access/FR-026/S3"
    test "🔒 the turn's usage is recorded and no gap is written", ctx do
      put_config(DelegatedCli, interrupt_grace_ms: 5_000, exit_grace_ms: 5_000)
      fake_cli!(interruptible_script(ctx.marker))

      test = self()

      task =
        Task.async(fn ->
          Invoke.invoke_metered(
            Cli,
            ctx.instruction,
            paths(ctx.attribution),
            [deadline_ms: @deadline, on_event: on_event(test)],
            ctx.attribution
          )
        end)

      assert_receive {:event, :tool_open}, 10_000, "the child never opened its tool call"
      :ok = Cli.interrupt(task.pid)

      assert {:interrupted, _reason, _events} = Task.await(task, 15_000)

      units = MeteringObserved.units(ctx.attribution.run_ref)
      assert units != [], "the interrupted turn left nothing on the ledger"

      assert Enum.any?(units, &(to_string(&1["quantity"]) == "7")),
             "the turn's 7 output tokens were not recorded: #{inspect(units)}"

      assert MeteringObserved.gaps(ctx.attribution.run_ref) == [],
             "an accounting gap was written for a turn the harness accounted for"
    end
  end

  # --- the fixture -----------------------------------------------------------

  defp start_invocation(ctx) do
    test = self()

    Task.async(fn ->
      Cli.invoke(
        ctx.instruction,
        paths(ctx.attribution),
        deadline_ms: @deadline,
        on_event: on_event(test)
      )
    end)
  end

  # Tells the test what the child has said so far, by kind.
  defp on_event(test) do
    fn event ->
      raw = Wire.raw(event)

      cond do
        raw["type"] == "system" and raw["subtype"] == "init" ->
          send(test, {:event, :init})

        get_in(raw, ["event", "content_block", "type"]) == "tool_use" ->
          send(test, {:event, :tool_open})

        true ->
          :ok
      end
    end
  end

  defp invoke(ctx) do
    Cli.invoke(ctx.instruction, paths(ctx.attribution), deadline_ms: @deadline)
  end

  defp paths(attribution) do
    {:ok, storage_path} = Filesystem.run_path(attribution)
    {:ok, cwd} = Filesystem.ensure_workspace(attribution)
    %{storage_path: storage_path, cwd: cwd}
  end

  # The checks every script opens with. A refusal is a `result` whose text
  # names it, so a test reads the reason as the turn's answer.
  defp preamble(marker) do
    """
    refuse() {
      printf '{"type":"result","subtype":"success","is_error":true,"result":"%s"}\\n' "$1"
      exit 9
    }
    case " $* " in *" --input-format stream-json "*) ;; *) refuse "no --input-format stream-json in argv";; esac
    case "$*" in *#{marker}*) refuse "the instruction is in argv";; esac
    IFS= read -r first || refuse "nothing on stdin"
    case "$first" in *'"user"'*#{marker}*) ;; *) refuse "the first stdin line is not the instruction as a user message";; esac
    printf '%s\\n' '{"type":"system","subtype":"init","claude_code_version":"2.1.280","apiKeySource":"ANTHROPIC_API_KEY","model":"claude-sonnet-4-5-20250929","session_id":"s-1"}'
    """
  end

  defp answering_script(marker) do
    preamble(marker) <>
      """
      printf '%s\\n' '{"type":"result","subtype":"success","is_error":false,"result":"ok","usage":{"input_tokens":11,"output_tokens":3},"total_cost_usd":0.01,"session_id":"s-1","uuid":"u-1"}'
      while IFS= read -r line; do :; done
      exit 0
      """
  end

  defp interruptible_script(marker) do
    preamble(marker) <>
      """
      printf '%s\\n' '{"type":"stream_event","event":{"type":"content_block_start","content_block":{"type":"tool_use","id":"toolu_1","name":"Bash"}}}'
      while IFS= read -r line; do
        case "$line" in
          *control_request*interrupt*|*interrupt*control_request*)
            rid=$(printf '%s' "$line" | sed -n 's/.*"request_id" *: *"\\([^"]*\\)".*/\\1/p')
            printf '{"type":"control_response","response":{"subtype":"success","request_id":"%s"}}\\n' "$rid"
            printf '%s\\n' '{"type":"user","message":{"role":"user","content":[{"type":"text","text":"[Request interrupted by user]"}]}}'
            printf '%s\\n' '{"type":"result","subtype":"error_during_execution","is_error":true,"usage":{"input_tokens":11,"output_tokens":7},"total_cost_usd":0.02,"session_id":"s-1","uuid":"u-2"}'
            ;;
        esac
      done
      exit 0
      """
  end

  # Starts a command that outlives any grace here, and stops reading stdin.
  defp deaf_script(marker, sleep_marker) do
    preamble(marker) <>
      """
      exec /bin/sleep #{sleep_marker}
      """
  end

  defp fake_cli!(body) do
    dir =
      Path.join([
        System.tmp_dir!(),
        "stop-a-run-at-once",
        "cli-#{System.unique_integer([:positive])}"
      ])

    File.mkdir_p!(dir)
    path = Path.join(dir, "fake-cli")
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
    on_exit(fn -> File.rm_rf(dir) end)

    put_config(DelegatedCli, command: path)
    path
  end

  # A sleep duration nothing else on this host is using, so `pgrep` on it is a
  # statement about this test's child alone.
  defp long_marker, do: "#{300 + System.unique_integer([:positive])}"

  defp pids(marker) do
    {out, _} = System.cmd("sh", ["-c", "pgrep -f '^/bin/sleep #{marker}$' || true"])
    String.split(out, "\n", trim: true)
  end

  defp reap(marker) do
    System.cmd("sh", ["-c", "pkill -f '^/bin/sleep #{marker}$' || true"])
    :ok
  end
end
