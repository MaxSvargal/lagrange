# protects: coding-loop/FR-2179 a turn kind is one declaration, launched by one function under the walls every kind keeps
defmodule Lagrange.Loop.TurnTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Config, Turn}
  alias Lagrange.Loop.Turn.Registry

  defmodule Probe do
    @moduledoc false
    use Lagrange.Loop.Turn

    @impl true
    def name, do: :probe

    @impl true
    def entry(_task, _ctx), do: :mechanical

    @impl true
    def tools(_ctx), do: "Read,Grep"

    @impl true
    def schema, do: %{"type" => "object", "properties" => %{"seen" => %{"type" => "string"}}}

    @impl true
    def prompt(task, _args), do: "Probe task #{task.id}."
  end

  defmodule Lead do
    @moduledoc false
    use Lagrange.Loop.Turn

    @impl true
    def name, do: :lead

    @impl true
    def prompt(_task, _args), do: "Lead."

    @impl true
    def next(:pass, _ctx), do: {:turn, :probe}
    def next(_outcome, _ctx), do: :tick
  end

  defmodule Triage do
    @moduledoc false
    use Lagrange.Loop.Turn

    @impl true
    def name, do: :triage_probe

    @impl true
    def prompt(_task, _args), do: "Triage."

    @impl true
    def next(:findings, _ctx), do: {:turn, :tirage}
    def next(_outcome, _ctx), do: :tick
  end

  @task %{id: "1.1", change: "c", text: "One"}

  # A seat whose account answers with `calls` counted through the request's on_call, and sends
  # the request and the launch to the test process.
  defp seat(config, dir, calls \\ []) do
    me = self()

    %{
      config: config,
      worktree: dir,
      radius: :normal,
      session_entry: Config.model(config, :coder, :normal),
      spent: 0,
      soft: Path.join(dir, "soft"),
      launch_id: "c/1.1",
      task_kind: fn -> :code end,
      account: fn request, launch ->
        send(me, {:request, request, launch})
        Enum.each(calls, fn {context, call} -> request.on_call.(context, call) end)
        {:ok, %{session_id: "s1", events: [], note: nil, text: "", wall_ms: 1, halted: false}}
      end
    }
  end

  defp call(key, input), do: %{key: key, input: input, output: 10}

  @tag scenario: "coding-loop/FR-2179/S1"
  test "a product kind launches from its declaration with no runner edit", %{dir: dir} do
    config = Config.validate(turn_kinds: [Probe, Lead])

    assert Registry.follow(config, Lead, :pass) == Probe

    a = %{prompt: Probe.prompt(@task, %{}), resume: nil}
    assert {:ok, turn} = Turn.run(Probe, seat(config, dir), a, @task)
    assert_received {:request, request, launch}

    assert request.model == Config.tier(config, :mechanical, :normal)
    assert request.tools == "Read,Grep"
    assert request.prompt == "Probe task 1.1."
    assert request.schema == Probe.schema()
    assert launch.brief.model == request.model[:model]
    assert turn.kind == :probe

    runner = File.read!(Path.expand("../../../lib/lagrange/loop/runner.ex", __DIR__))
    refute runner =~ ~r/:probe\b|\bProbe\b|"probe"/
  end

  @tag scenario: "coding-loop/FR-2179/S1"
  test "every turn event names its kind", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    {{:ok, :converged, loop}, _script} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])

    assert [%{data: %{"kind" => "first"}}] = events(loop, "turn")
  end

  @tag scenario: "coding-loop/FR-2179/S2"
  test "a kind naming an unknown next kind is refused at start" do
    error = assert_raise ArgumentError, fn -> Config.validate(turn_kinds: [Triage]) end
    assert error.message =~ inspect(Triage)
    assert error.message =~ "tirage"
  end

  @tag scenario: "coding-loop/FR-2179/S2"
  test "a listed module that is not a kind is refused at start" do
    error = assert_raise ArgumentError, fn -> Config.validate(turn_kinds: [Enum]) end
    assert error.message =~ "Enum"
  end

  @tag scenario: "coding-loop/FR-2179/S3"
  test "the rewrite kind halts at the context budget as a coder turn does", %{dir: dir} do
    config = Config.validate([])
    budget = config[:session_tokens]
    a = %{prompt: "rewrite", resume: nil}

    seat = seat(config, dir, [{budget - 1, call("m1", 100)}, {budget, call("m2", 100)}])
    assert {:ok, %{halt: :budget, kind: :rewrite}} = Turn.run(Turn.Rewrite, seat, a, @task)
  end

  @tag scenario: "coding-loop/FR-2179/S3"
  test "the rewrite kind halts at the session spend as a coder turn does", %{dir: dir} do
    config = Config.validate(session_spend: 1.0)
    total = Turn.session_total(config)
    a = %{prompt: "rewrite", resume: nil}

    seat = seat(config, dir, [{1_000, call("m1", total)}])
    assert {:ok, %{halt: :total, kind: :rewrite}} = Turn.run(Turn.Rewrite, seat, a, @task)
  end
end
