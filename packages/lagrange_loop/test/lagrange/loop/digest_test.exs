# protects: coding-loop/FR-2041 one digest answers the person's standing questions, each section with its record
defmodule Lagrange.Loop.DigestTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Digest
  alias Lagrange.Loop.Store.LedgerEntry

  @now ~U[2026-12-05 10:05:00Z]
  @day 86_400

  defp row(minutes, ago_s) do
    %{
      "kind" => "mix prepush",
      "seconds" => minutes * 60,
      "exit" => 0,
      "at" => Integer.to_string(DateTime.to_unix(@now) - ago_s),
      "project" => nil
    }
  end

  defp seed!(root, kind, key, ago_s, data) do
    Ash.Seed.seed!(LedgerEntry, %{
      repo_root: root,
      kind: kind,
      key: key,
      state: "open",
      text: "#{kind} #{key}",
      person: "watch",
      data: data,
      inserted_at: DateTime.add(@now, -ago_s)
    })
  end

  defp fixture(dir) do
    root =
      repo!(dir, %{
        "a-change" => planned("status: approved\n"),
        "b-change" => planned("status: approved\npriority: 1\n")
      })

    seed!(root, "lane", "base-gate", 30 * 60, %{"gate_run" => "R1", "gate" => "mix prepush"})
    seed!(root, "vitals", "vitals:2026-12-05T09:45:00Z", 20 * 60, %{"load_per_core" => 0.4})
    seed!(root, "vitals", "vitals:2026-12-05T08:45:00Z", 80 * 60, %{"load_per_core" => 0.9})
    seed!(root, "plan", "p1", 60, %{"due" => "2026-12-05T14:00:00Z"})

    cursor = Path.join([dir, "state", "lagrange", "checkin-cursor"])
    File.mkdir_p!(Path.dirname(cursor))
    File.write!(cursor, "2026-12-05T09:00:00Z")
    {root, cursor}
  end

  defp opts(dir) do
    [
      now: @now,
      seams: [
        history: fn -> for {m, d} <- [{45, 1}, {50, 2}, {55, 3}], do: row(m, d * @day) end,
        gate_status: fn _repo, "R1" -> :running end
      ],
      checkin: [state_dir: Path.join(dir, "state"), load: fn -> 4.0 end, cpus: 10]
    ]
  end

  @tag scenario: "coding-loop/FR-2041/S1"
  test "coding-loop/FR-2041/S1 the digest answers the person's standing questions",
       %{dir: dir} do
    {root, cursor} = fixture(dir)

    digest = root |> Digest.read(opts(dir)) |> JSON.encode!() |> JSON.decode!()

    for {name, section} <- digest, do: assert(is_binary(section["source"]), name)

    assert digest["checkin"]["report"]["since"] == "2026-12-05T09:00:00Z"
    assert File.read!(cursor) == "2026-12-05T09:00:00Z"

    assert [gate] = digest["gates"]["runs"]
    assert gate["run"] == "R1"
    assert gate["kind"] == "mix prepush"
    assert gate["elapsed_s"] == 30 * 60
    assert gate["median_s"] == 50 * 60

    assert ["b-change: " <> _, "a-change: " <> _] = digest["queue"]["changes"]

    assert digest["vitals"]["entry"]["key"] == "vitals:2026-12-05T09:45:00Z"
    assert [%{"key" => "p1", "due" => "2026-12-05T14:00:00Z"}] = digest["plan"]["items"]
    assert digest["started"]["changes"] == []

    green = digest["estimates"]["green"]
    assert green["run"] == "R1"
    assert green["remaining_s"] == 20 * 60
    assert digest["estimates"]["staging"]["after"] == "R1"

    assert Digest.format(Digest.read(root, opts(dir))) =~ "to green: 20 min, after mix prepush R1"
  end

  test "with no running gate the estimate is no run", %{dir: dir} do
    root = repo!(dir, %{})
    opts = put_in(opts(dir), [:seams, :gate_status], fn _repo, _run -> :finished end)

    assert Digest.read(root, opts)["estimates"]["green"] == %{"run" => nil, "text" => "no run"}
  end
end
