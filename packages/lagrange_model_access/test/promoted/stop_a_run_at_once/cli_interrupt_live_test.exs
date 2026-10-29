defmodule Lagrange.Promoted.StopARunAtOnce.CliInterruptLiveTest do
  @moduledoc """
  The real agent CLI aborts a running command on an interrupt and keeps the
  conversation (`model-access/FR-026/S4`).

  It runs the real harness through the platform's own launch: confined, from a per-run home,
  with the instruction on the stream-JSON stdin.

  1. The first turn is given a codeword and told to run a `sleep` long enough
     to outlive the test. Once that `sleep` is running, the turn is
     interrupted. The harness must end it with its own `result` well within
     the interrupt grace, and the `sleep` must be gone.
  2. The session is then resumed with a new message asking for the codeword.
     The answer must carry it: the interrupted turn's conversation survived.

  Tagged `:integration_cli`. It runs only with `LAGRANGE_INTEGRATION_CLI=1`, which
  `contract.yaml` declares under `requires:`, so a host without the tier
  reports this scenario as ungradeable rather than passed. On that tier a
  missing credential FAILS: a grader that skips when it cannot reach the thing
  it grades would pass by doing nothing.
  """
  use Lagrange.Platform.DataCase, async: true

  @moduletag :integration_cli
  @moduletag timeout: 300_000

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.ModelAccess.Backend.DelegatedCli
  alias Lagrange.ModelAccess.Cli
  alias Lagrange.ModelAccess.Cli.Interruption
  alias Lagrange.ModelAccess.TestSupport.Eventually
  alias Lagrange.Storage.Filesystem

  @interrupt_grace_ms 10_000

  setup do
    token = System.get_env("CLAUDE_CODE_OAUTH_TOKEN")

    if token in [nil, ""] do
      flunk("""
      CLAUDE_CODE_OAUTH_TOKEN is not exported. This grader launches the real
      CLI; export the credential first (never inline it on a command line).
      """)
    end

    # `config/test.exs` never forwards the tier's credential; the tier's tests
    # turn it on for themselves, as `corpus_live_test.exs` does.
    previous_model = Lagrange.Config.get_env(:lagrange_engine, Lagrange.Engine.Roles.Model, [])

    with_config(:lagrange_engine, [
      {Lagrange.Engine.Roles.Model, Keyword.put(previous_model, :dev_ambient_credentials?, true)}
    ])

    previous = Lagrange.Config.get_env(:lagrange_model_access, DelegatedCli)

    with_config(:lagrange_model_access, [
      {DelegatedCli,
       Keyword.merge(previous || [],
         interrupt_grace_ms: @interrupt_grace_ms,
         exit_grace_ms: 5_000
       )}
    ])

    attribution = %{
      tenant_ref: Ash.UUID.generate(),
      run_ref: Ash.UUID.generate(),
      environment_ref: Ash.UUID.generate(),
      interaction_ref: "live-interrupt:execute"
    }

    {:ok, storage_path} = Filesystem.run_path(attribution)
    {:ok, cwd} = Filesystem.ensure_workspace(attribution)

    sleep_marker = "#{900 + rem(System.unique_integer([:positive]), 9_000)}"
    on_exit(fn -> System.cmd("sh", ["-c", "pkill -f 'sleep #{sleep_marker}$' || true"]) end)

    {:ok,
     paths: %{storage_path: storage_path, cwd: cwd},
     codeword: "PELICAN-#{System.unique_integer([:positive])}",
     sleep_marker: sleep_marker}
  end

  @tag subject: "model-access/FR-026/S4"
  test "🔒 an interrupt aborts the running command, and the resumed session remembers", ctx do
    test = self()

    first =
      "The codeword is #{ctx.codeword}. Remember it. Now use the Bash tool to run " <>
        "exactly this command and wait for it: sleep #{ctx.sleep_marker}"

    task =
      Task.async(fn ->
        Cli.invoke(first, ctx.paths,
          tools: ["Bash"],
          max_turns: 4,
          on_event: fn event -> send(test, {:event, Wire.raw(event)}) end
        )
      end)

    session = await_session()

    Eventually.value!(fn -> sleeping(ctx.sleep_marker) end, &(&1 != []),
      timeout: 120_000,
      interval: 250,
      label: "the harness to be running `sleep #{ctx.sleep_marker}`"
    )

    started = System.monotonic_time(:millisecond)
    :ok = Cli.interrupt(task.pid)
    result = Task.await(task, 60_000)
    elapsed = System.monotonic_time(:millisecond) - started

    assert {:error, %Interruption{events: events}} = result

    assert Wire.result(events) != nil,
           "the interrupted turn ended with no terminal event: it was forced, not interrupted"

    assert elapsed < @interrupt_grace_ms + 5_000,
           "the interrupt took #{elapsed} ms to end the turn"

    Eventually.value!(fn -> sleeping(ctx.sleep_marker) end, &(&1 == []),
      timeout: 10_000,
      label: "the interrupted command to be gone"
    )

    assert {:ok, %{text: text}} =
             Cli.invoke(
               "Reply with only the codeword from my first message, nothing else.",
               ctx.paths,
               tools: [],
               max_turns: 1,
               resume_session_id: session
             )

    assert text =~ ctx.codeword, """
    The resumed session did not answer from before the interrupt.
    Expected #{ctx.codeword}, got: #{inspect(text)}
    """
  end

  defp await_session do
    receive do
      {:event, %{"type" => "system", "subtype" => "init", "session_id" => id}}
      when is_binary(id) ->
        id

      {:event, _other} ->
        await_session()
    after
      120_000 -> flunk("the harness announced no session")
    end
  end

  defp sleeping(marker) do
    {out, _} = System.cmd("sh", ["-c", "pgrep -f 'sleep #{marker}$' || true"])
    String.split(out, "\n", trim: true)
  end
end
