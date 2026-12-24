defmodule Lagrange.Loop.AnswerStalledTest do
  # protects: coding-loop/FR-2151 an answer to a stalled run is recorded on the
  # stall's one open item and queues a restart; a superseded run is refused.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the answer runs mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Inbox, Stalls}
  alias Lagrange.Loop.Store.{Item, Loop, TaskRun}

  defp run!(root, change, end_run, outcome) do
    loop =
      Ash.create!(Loop, %{repo_root: root, changes: [change], base: "main", kind: "code"},
        action: :start
      )

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: change, task: "1.1", branch: "b/#{loop.id}"},
        action: :start
      )

    run = end_run.(run)
    {Ash.update!(loop, %{outcome: outcome}, action: :finish), run}
  end

  defp stalled!(root, change),
    do: run!(root, change, &Ash.update!(&1, %{}, action: :stall), :stalled)

  defp parked!(root, change),
    do: run!(root, change, &Ash.update!(&1, %{ask: "which sku?"}, action: :park), :waiting)

  defp ask!(root, change, loop) do
    Inbox.alert(root, nil, %{
      kind: "stalled",
      addressee: "person",
      change: change,
      key: Stalls.key(change, loop.id),
      reason: "task 1.1 stalled 3 times"
    })
  end

  defp answer!(root, args) do
    out =
      File.cd!(root, fn ->
        capture_io(fn ->
          status =
            try do
              Mix.Tasks.Lagrange.Loop.command(["answer" | args], [])
              0
            catch
              :exit, {:shutdown, code} -> code
            end

          send(self(), {:status, status})
        end)
      end)

    assert_received {:status, status}
    {out, status}
  end

  defp open(change),
    do: Item |> Ash.read!() |> Enum.filter(&(&1.change == change and is_nil(&1.closed_at)))

  @tag scenario: "coding-loop/FR-2151/S1"
  test "a stalled run takes an answer on the item that asks about it", %{dir: dir} do
    root = repo!(dir, %{})
    {loop, run} = stalled!(root, "c")
    ask!(root, "c", loop)

    assert {out, 0} = answer!(root, [run.id, "use the cached fixture"])
    assert out =~ "restart queued"

    assert [%{kind: "stalled", decision: "use the cached fixture", key: "stalled:c:" <> _}] =
             open("c")
  end

  @tag scenario: "coding-loop/FR-2151/S2"
  test "a stalled run in a batch counts as recorded", %{dir: dir} do
    root = repo!(dir, %{})
    {_loop, a} = parked!(root, "a")
    {_loop, b} = stalled!(root, "b")

    assert {out, 0} = answer!(root, ["--runs", "#{a.id},#{b.id}", "go on"])
    assert out =~ "run #{a.id}: answer recorded"
    assert out =~ "run #{b.id}: restart queued"
    target = Stalls.target(b)
    assert [%{decision: "go on", target: ^target}] = open("b")
  end

  @tag scenario: "coding-loop/FR-2151/S3"
  test "a superseded stalled run is refused and records nothing", %{dir: dir} do
    root = repo!(dir, %{})
    {_loop, old} = stalled!(root, "c")
    {newer, _run} = stalled!(root, "c")

    error = assert_raise Mix.Error, fn -> answer!(root, [old.id, "again"]) end
    assert error.message =~ "superseded by loop #{String.slice(newer.id, 0, 8)}"
    assert open("c") == []
  end
end
