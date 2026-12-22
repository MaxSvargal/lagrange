# guards: a reviewer prompt past its model's window left the review turn empty and parked
# finished changes as unknown: the prompt leaves lock, translation and generated files out and
# caps its stat, goes to a model whose window holds it, and an empty review turn is retried on
# the fallback model and then requeued, never an unknown and never a park.
defmodule Lagrange.Loop.ReviewFaultTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Finish, HarnessVerdict, Inbox}
  alias Lagrange.Loop.Stand.ScriptedAgent
  alias Lagrange.Loop.Turn.Review

  @config "[models: [coder: \"opus\", reviewer: \"claude-sonnet-5\", fallback: \"sonnet\"]]"
  @req "x/FR-#{200 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """
  @one %{
    "c" =>
      planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/c1.ex`"]), spec: @spec_text})
  }
  @empty %{note: :none, calls: [{326_573, []}], output: 2}

  defp fixture(dir), do: repo!(dir, @one, config: @config)

  defp entry(window), do: [model: "m", window: window, max_output: 64_000]

  test "the prompt leaves lock and translation files out and caps its stat", %{dir: dir} do
    root = fixture(dir)
    base = git!(root, ["rev-parse", "HEAD"])

    files =
      Map.new(1..320, &{"lib/f#{&1}.ex", "x\n"})
      |> Map.merge(%{"mix.lock" => "%{}\n", "priv/gettext/de/default.po" => "msgid \"\"\n"})

    for {path, text} <- files do
      File.mkdir_p!(Path.dirname(Path.join(root, path)))
      File.write!(Path.join(root, path), text)
    end

    git!(root, ["add", "-A"])
    git!(root, ["commit", "-qm", "many"])

    prompt = Finish.prompt(root, "c", base)

    refute prompt =~ "mix.lock"
    refute prompt =~ "default.po"
    assert prompt =~ "lib/f1.ex"
    assert prompt =~ "320 files changed"
    assert length(Regex.scan(~r/^ ?lib\/f\d+\.ex /m, prompt)) == 80
    assert prompt =~ "240 more changed files, by directory:\n- lib: 240\n"
  end

  test "a prompt past the reviewer's window goes to the configured wider model" do
    config = [
      models: [
        reviewer: [coupled: entry(200_000)],
        fallback: [coupled: entry(1_000_000)]
      ]
    ]

    ctx = %{config: config, radius: :coupled, role: :reviewer}

    assert Review.fitting(String.duplicate("x", 400_000), ctx) == :reviewer
    assert Review.fitting(String.duplicate("x", 600_000), ctx) == :fallback
  end

  test "an empty review turn is asked again on the fallback model, not as an unknown",
       %{dir: dir} do
    root = fixture(dir)
    review = ScriptedAgent.start([@empty, verdict("pass")])

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok"}}], review: review)

    assert [first, second] = ScriptedAgent.requests(review)
    assert first.model[:model] != "sonnet"
    assert second.model[:model] == "sonnet"
    assert [%{data: %{"verdict" => "pass"}}] = events(loop, "reviewed")
    assert events(loop, "finish_parked") == []
  end

  test "review turns empty on both models requeue the finish, never park it", %{dir: dir} do
    root = fixture(dir)

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok"}}], review: [@empty, @empty])

    assert [%{data: %{"verdict" => "empty"}}] = events(loop, "reviewed")
    assert events(loop, "finish_parked") == []
    assert [%{data: %{"review" => "empty"}}] = events(loop, HarnessVerdict.requeued())
    assert [item] = Enum.filter(Inbox.items(root), &is_nil(&1.closed_at))
    assert item.key == "harness:review:c"
    assert item.addressee == "orchestrator"
  end
end
