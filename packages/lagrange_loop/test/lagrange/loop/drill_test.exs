defmodule Lagrange.Loop.DrillTest do
  # protects: coding-loop/FR-1961 a drill refuses a live loop's database,
  # is red past its bound, and the vitals print each retirement clause.
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.Drill
  alias Lagrange.Loop.Store.{Event, Item}

  @live "ecto://lagrange@localhost:5432/lagrange_loop"
  @copy "ecto://drill@localhost:5432/lagrange_loop_drill"

  defp copy!(dir, database) do
    copy = Path.join(dir, "copy")
    File.mkdir_p!(copy)
    File.write!(Path.join(copy, "drill.exs"), inspect(user: "loopdrill", database: database))
    copy
  end

  defp fakes(detected_after, healed_after) do
    me = self()

    [
      live: [@live],
      inject: fn fault, _profile ->
        send(me, {:injected, fault})
        :ok
      end,
      observe: fn _fault, at ->
        {DateTime.add(at, detected_after * 60), DateTime.add(at, healed_after * 60)}
      end
    ]
  end

  @tag scenario: "coding-loop/FR-1961/S1"
  test "a drill against a live loop is refused", %{dir: dir} do
    copy = copy!(dir, "ecto://drill:other@127.0.0.1:5432/lagrange_loop")

    assert {:error, why} = Drill.run("build_deleted", copy, fakes(1, 2))
    assert why =~ "lagrange_loop"
    refute_received {:injected, _}
    assert [] = Event |> Ash.Query.filter(kind == "drill") |> Ash.read!()
  end

  @tag scenario: "coding-loop/FR-1961/S1"
  test "a copy with its own database is drilled", %{dir: dir} do
    copy = copy!(dir, @copy)

    assert {:ok, %{verdict: :green}} = Drill.run("build_deleted", copy, fakes(3, 12))
    assert_received {:injected, "build_deleted"}
  end

  @tag scenario: "coding-loop/FR-1961/S2"
  test "a drill past its bound is red", %{dir: dir} do
    copy = copy!(dir, @copy)

    assert {:ok, result} = Drill.run("build_deleted", copy, fakes(7, 12))
    assert result.verdict == :red
    assert result.line =~ "bound of 5 min"
    assert result.line =~ "7.0 min"

    assert [%{data: data}] = Event |> Ash.Query.filter(kind == "drill") |> Ash.read!()
    assert data["verdict"] == "red"
    assert data["detect_min"] == 7.0
    assert data["detect_bound"] == 5
  end

  @tag scenario: "coding-loop/FR-1961/S2"
  test "a heal within its own bound does not turn a late detection green" do
    at = ~U[2026-12-01 12:00:00Z]

    assert %{verdict: :red} =
             Drill.verdict(
               "build_deleted",
               at,
               DateTime.add(at, 6 * 60),
               DateTime.add(at, 6 * 60)
             )

    assert %{verdict: :green} =
             Drill.verdict(
               "build_deleted",
               at,
               DateTime.add(at, 4 * 60),
               DateTime.add(at, 19 * 60)
             )
  end

  @tag scenario: "coding-loop/FR-1961/S3"
  test "the vitals print each retirement clause" do
    Ash.create!(
      Event,
      %{repo_root: "/srv/loop/lagrange", kind: "bridge", data: %{"script" => "resume-lanes.sh"}},
      action: :record
    )

    for i <- 1..20 do
      item =
        Lagrange.Loop.Inbox.open("/srv/loop/lagrange", %{
          kind: "alert",
          addressee: "orchestrator",
          reason: "a cause",
          evidence: "a file",
          key: "alert:drill:#{i}",
          data: %{"key" => "drill:#{i}"}
        })

      if i <= 19, do: Ash.update!(item, %{}, action: :close)
    end

    lines = Drill.lines(Drill.vitals())

    assert Enum.find(lines, &(&1 =~ "no bridge script ran")) =~ "not met (1)"
    healed = Enum.find(lines, &(&1 =~ "90 % healed without a person"))
    assert healed =~ ": met (95"
    assert Enum.find(lines, &(&1 =~ "every drill was green")) =~ "unknown (no value)"
    assert "lane-retirement condition: not met" in lines

    assert [_ | _] = Item |> Ash.Query.filter(kind == "alert") |> Ash.read!()
  end
end
