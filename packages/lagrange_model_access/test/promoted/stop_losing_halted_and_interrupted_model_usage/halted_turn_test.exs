defmodule Lagrange.Promoted.StopLosingHaltedAndInterruptedModelUsage.HaltedTurnTest do
  @moduledoc """
  Promoted out of the archived change stop-losing-halted-and-interrupted-model-usage.

  `model-access/FR-041` -- a caller that halts an invocation at its goal
  gets the turn's own account.

  The child is a shell script playing the harness's side of the stream-JSON
  protocol, as in `Lagrange.Promoted.StopARunAtOnce.CliInterruptTest`: the argv,
  the confinement, the stdin channel, the read loop and the metering stay
  under test. The caller's `on_event` halts at the first tool call.

  The wrong implementations this is written against:

    * **A halt that ends the port at once.** No terminal line is read, so
      the ledger holds an `:unmeterable` row for a turn the harness could
      have accounted for (S1 fails).
    * **A halt that waits unbounded for the child.** A deaf child holds the
      caller until the no-output deadline (S2 fails).
    * **A halt that keeps calling the callback.** The caller's goal is
      reached once; a second delivery would paint over it (S3 fails).
  """
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.ModelAccess.TestSupport.Config, only: [put_config: 2]

  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.ModelAccess.Backend.DelegatedCli
  alias Lagrange.ModelAccess.Cli
  alias Lagrange.ModelAccess.Cli.Invoke
  alias Lagrange.ModelAccess.TestSupport.MeteringObserved
  alias Lagrange.Storage.Filesystem

  @moduletag :capture_log

  @deadline 20_000

  setup do
    root =
      Path.join([System.tmp_dir!(), "halted-turn", "root-#{System.unique_integer([:positive])}"])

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

  describe "model-access/FR-041/S1" do
    @tag subject: "model-access/FR-041/S1"
    test "a halted turn is metered from the harness's own terminal event", ctx do
      put_config(DelegatedCli, interrupt_grace_ms: 5_000, exit_grace_ms: 5_000)
      fake_cli!(answering_after_interrupt(ctx.marker, 3))

      started = System.monotonic_time(:millisecond)
      assert {:interrupted, {:halted, :delivered}, events} = halted_invocation(ctx)
      elapsed = System.monotonic_time(:millisecond) - started

      assert elapsed < 4_000,
             "the halt took #{elapsed} ms: the child answered the interrupt at once"

      terminal = Wire.raw_result(events)

      assert terminal["usage"]["output_tokens"] == 7,
             "the harness's terminal event was not carried back: #{inspect(terminal)}"

      units = MeteringObserved.units(ctx.attribution.run_ref)

      assert Enum.any?(units, &(to_string(&1["quantity"]) == "7")),
             "the halted turn's 7 output tokens were not recorded: #{inspect(units)}"

      refute Enum.any?(units, &(&1["measurement"] == "unmeterable")),
             "a turn the harness accounted for was recorded as not measurable"

      assert MeteringObserved.gaps(ctx.attribution.run_ref) == []
    end
  end

  describe "model-access/FR-041/S2" do
    @tag subject: "model-access/FR-041/S2"
    test "a child that does not answer the halt is ended within the graces", ctx do
      put_config(DelegatedCli, interrupt_grace_ms: 300, exit_grace_ms: 300)
      fake_cli!(deaf_after_start(ctx.marker))

      started = System.monotonic_time(:millisecond)
      assert {:interrupted, {:halted, :delivered}, events} = halted_invocation(ctx)
      elapsed = System.monotonic_time(:millisecond) - started

      assert Wire.result(events) == nil
      assert elapsed < 300 + 300 + 2_500, "the forced end took #{elapsed} ms"

      assert [%{"measurement" => "unmeterable"} = unit] =
               MeteringObserved.units(ctx.attribution.run_ref)

      assert unit["quantity"] in [nil, ""]
      assert MeteringObserved.gaps(ctx.attribution.run_ref) == []
    end
  end

  describe "model-access/FR-041/S3" do
    @tag subject: "model-access/FR-041/S3"
    test "the caller is not called again after it halted", ctx do
      put_config(DelegatedCli, interrupt_grace_ms: 5_000, exit_grace_ms: 5_000)
      fake_cli!(answering_after_interrupt(ctx.marker, 3))

      assert {:interrupted, {:halted, :delivered}, _events} = halted_invocation(ctx)

      calls = for _ <- 1..3, receive_call?(), do: :called
      assert length(calls) == 1, "the caller was called #{length(calls)} times after its goal"
    end
  end

  # Counts tool-call openings the caller saw: it halts on the first.
  defp halted_invocation(ctx) do
    test = self()

    on_event = fn event ->
      raw = Wire.raw(event)

      if get_in(raw, ["event", "content_block", "type"]) == "tool_use" do
        send(test, :tool_call)
        {:halt, :delivered}
      else
        :ok
      end
    end

    {:ok, storage_path} = Filesystem.run_path(ctx.attribution)
    {:ok, cwd} = Filesystem.ensure_workspace(ctx.attribution)

    result =
      Invoke.invoke_metered(
        Cli,
        ctx.instruction,
        %{storage_path: storage_path, cwd: cwd},
        [deadline_ms: @deadline, on_event: on_event],
        ctx.attribution
      )

    result
  end

  defp receive_call? do
    receive do
      :tool_call -> true
    after
      50 -> false
    end
  end

  defp preamble(marker) do
    """
    refuse() {
      printf '{"type":"result","subtype":"success","is_error":true,"result":"%s"}\\n' "$1"
      exit 9
    }
    case " $* " in *" --input-format stream-json "*) ;; *) refuse "no --input-format stream-json in argv";; esac
    IFS= read -r first || refuse "nothing on stdin"
    case "$first" in *'"user"'*#{marker}*) ;; *) refuse "the first stdin line is not the instruction";; esac
    printf '%s\\n' '{"type":"system","subtype":"init","claude_code_version":"2.1.280","apiKeySource":"ANTHROPIC_API_KEY","model":"claude-sonnet-4-5-20250929","session_id":"s-1"}'
    """
  end

  # Opens `extra + 1` tool calls, then ends its turn with usage once told to
  # stop.
  defp answering_after_interrupt(marker, extra) do
    tool_use =
      ~s({"type":"stream_event","event":{"type":"content_block_start","content_block":{"type":"tool_use","id":"toolu_1","name":"Write"}}})

    opens = String.duplicate("printf '%s\\n' '#{tool_use}'\n", extra + 1)

    preamble(marker) <>
      opens <>
      """
      while IFS= read -r line; do
        case "$line" in
          *control_request*interrupt*|*interrupt*control_request*)
            rid=$(printf '%s' "$line" | sed -n 's/.*"request_id" *: *"\\([^"]*\\)".*/\\1/p')
            printf '{"type":"control_response","response":{"subtype":"success","request_id":"%s"}}\\n' "$rid"
            printf '%s\\n' '{"type":"result","subtype":"error_during_execution","is_error":true,"usage":{"input_tokens":11,"output_tokens":7},"total_cost_usd":0.02,"session_id":"s-1","uuid":"u-2"}'
            ;;
        esac
      done
      exit 0
      """
  end

  # Opens a tool call, then ignores stdin.
  defp deaf_after_start(marker) do
    tool_use =
      ~s({"type":"stream_event","event":{"type":"content_block_start","content_block":{"type":"tool_use","id":"toolu_1","name":"Write"}}})

    preamble(marker) <>
      "printf '%s\\n' '#{tool_use}'\n" <>
      "exec /bin/sleep #{300 + System.unique_integer([:positive])}\n"
  end

  defp fake_cli!(body) do
    dir =
      Path.join([System.tmp_dir!(), "halted-turn", "cli-#{System.unique_integer([:positive])}"])

    File.mkdir_p!(dir)
    path = Path.join(dir, "fake-cli")
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
    on_exit(fn -> File.rm_rf(dir) end)

    put_config(DelegatedCli, command: path)
    path
  end
end
