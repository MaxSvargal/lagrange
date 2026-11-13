# protects: coding-loop/FR-284 a reviewer turn runs under the coder's guards and is recorded
defmodule Lagrange.Loop.ReviewerTurnTest do
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{HostProfile, Runner}

  defmodule FailingReviewer do
    @behaviour Lagrange.Loop.Agent

    @impl true
    def turn(request, opts) do
      send(opts[:test], {:review, File.ls!(opts[:slots]), request.on_call.(220_000, "msg-1")})
      {:error, "the CLI crashed"}
    end
  end

  @req "x/FR-#{200 + 1}"

  defp change(dir) do
    spec = """
    ## ADDED Requirements

    ### Requirement: `#{@req}` - a level

    The app SHALL keep a level.

    #### Scenario: kept {##{@req}/S1}
    - **WHEN** an item is saved
    - **THEN** its level is kept
    """

    repo!(
      dir,
      %{
        "c" => planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/c.ex`"]), spec: spec})
      },
      config: "[models: [coder: \"opus\", fallback: \"sonnet\"]]"
    )
  end

  defp profile!(dir) do
    path = Path.join(dir, "loop_host.exs")
    File.write!(path, inspect(root: Path.join(dir, "host_root"), lanes: 1))
    {:ok, profile} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})
    profile
  end

  @tag scenario: "coding-loop/FR-284/S1"
  test "a reviewer turn that fails runs once, in the slot, under the budget", %{dir: dir} do
    root = change(dir)
    profile = profile!(dir)
    slots = HostProfile.turns_dir(profile)

    {:ok, :waiting, loop} =
      Runner.run(root, ["c"],
        agent: ScriptedAgent,
        agent_opts: [script: ScriptedAgent.start([%{write: %{"lib/c.ex" => "ok"}}])],
        check: fn d, _, _, _ -> check(d) end,
        prepare: false,
        preflight: false,
        land: true,
        profile: profile,
        worktrees: Path.join(dir, "worktrees"),
        review: [agent: FailingReviewer, agent_opts: [test: self(), slots: slots]]
      )

    assert_received {:review, [_slot], :halt}
    refute_received {:review, _, _}
    assert [reviewed] = events(loop, "reviewed")
    assert reviewed.data["verdict"] == "unknown"
    assert reviewed.data["error"] =~ "the CLI crashed"
    assert [parked] = events(loop, "finish_parked")
    assert parked.data["reason"] =~ "the CLI crashed"
  end

  @tag scenario: "coding-loop/FR-284/S2"
  test "a reviewer turn is recorded as a turn of role reviewer", %{dir: dir} do
    root = change(dir)

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c.ex" => "ok"}}], review: [verdict("pass")])

    assert [turn] = Enum.filter(events(loop, "turn"), &(&1.data["role"] == "reviewer"))
    assert turn.data["input"] == 1000
    assert turn.data["output"] == 100
    assert is_binary(turn.data["session"])
  end
end
