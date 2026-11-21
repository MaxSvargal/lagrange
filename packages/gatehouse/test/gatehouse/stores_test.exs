defmodule Gatehouse.StoresTest do
  use ExUnit.Case, async: true

  alias Gatehouse.GitFixture
  alias Gatehouse.Store

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @notes """
  defmodule Fx.Notes do
    def add(root, line) do
      path = Path.join(root, "_build/x/notes.tsv")
      File.write!(path, line, [:append])
    end
  end
  """

  defp row(fields) do
    Map.merge(
      %{
        id: "notes",
        path: "_build/x/notes.tsv",
        class: "local",
        schema: "one note per line",
        writer: "mix fx.notes",
        readers: "a person",
        retention: "the checkout",
        merge: "none"
      },
      Map.new(fields)
    )
  end

  defp rows(root, stores) do
    {:ok, rows} = Store.rows(root, config: [stores: stores])
    rows
  end

  @tag scenario: "coding-loop/FR-705/S2"
  test "a package module writing an unregistered path is named, and a row clears it",
       %{tmp_dir: root} do
    GitFixture.put!(root, "packages/fx/lib/fx/notes.ex", @notes)

    assert [failure] = Store.check(root, rows(root, []))
    assert failure =~ "Fx.Notes (packages/fx/lib/fx/notes.ex:3) writes _build/x/notes.tsv"

    assert Store.check(root, rows(root, [row([])])) == []
  end

  @tag scenario: "coding-loop/FR-705/S3"
  test "a local path git tracks is refused, naming the row and the file", %{tmp_dir: root} do
    GitFixture.repo!(root, %{"_build/x/notes.tsv" => "a note\n"})

    assert [failure] = Store.check(root, rows(root, [row([])]))
    assert failure =~ "store notes (local) is tracked by git at _build/x/notes.tsv"

    assert Store.check(root, rows(root, [row(path: "_build/y/*.tsv")])) == []
  end

  test "an id contributed twice is refused, naming both contributors", %{tmp_dir: root} do
    assert {:error, [message]} =
             Store.register([{"Fx.Config", [row([])]}, {".gatehouse.exs", [row([])]}])

    assert message == "store notes is contributed by Fx.Config and .gatehouse.exs"
    assert {:ok, _} = Store.rows(root, config: [stores: [row([])]])
  end

  test "two rows claiming one path and an unknown class are named", %{tmp_dir: root} do
    failures = Store.check(root, rows(root, [row([]), row(id: "copy", class: "cache")]))

    assert "_build/x/notes.tsv is claimed by stores notes and copy" in failures
    assert Enum.any?(failures, &(&1 =~ ~s(store copy: class "cache" is none of)))
  end

  test "gatehouse registers its event file as telemetry", %{tmp_dir: root} do
    assert %{class: "telemetry", contributor: "gatehouse"} =
             root |> rows([]) |> Enum.find(&String.ends_with?(&1.path, "events.jsonl"))
  end

  @tag scenario: "coding-loop/FR-706/S2"
  test "a schema that maps eight of the nine identity fields is named with the missing one",
       %{tmp_dir: root} do
    nine = Enum.map(Store.identity(), &{&1, &1})
    eight = Enum.reject(nine, &(elem(&1, 0) == "session"))
    run = fn identity -> row(id: "runs", class: "run", path: "table:runs", identity: identity) end

    assert [failure] = Store.check(root, rows(root, [run.(eight)]))
    assert failure == "store runs: its schema maps no session of the identity"

    assert [_] = Store.check(root, rows(root, [run.([{"at", "inserted_at"} | eight])]))
    assert Store.check(root, rows(root, [run.(nine)])) == []

    assert Store.check(
             root,
             rows(root, [run.(Enum.map_join(nine, " ", fn {k, v} -> "#{k}=#{v}" end))])
           ) == []
  end

  @tag scenario: "coding-loop/FR-710/S1"
  test "duplicates are listed with their readers, never failed; an unknown one fails",
       %{tmp_dir: root} do
    shipped = rows(root, [])

    assert Store.check(root, shipped) == []
    assert friction = Enum.find(Store.warnings(shipped), &(&1 =~ "friction.tsv"))
    assert friction =~ "duplicates events"
    assert friction =~ "Gatehouse.Friction"

    assert [failure] = Store.check(root, rows(root, [row(duplicate_of: "nope")]))
    assert failure == "store notes: duplicate_of names no store nope"
  end

  @tag scenario: "coding-loop/FR-711/S1"
  test "a new local file outside the root fails, naming the row and the root",
       %{tmp_dir: root} do
    assert [failure] =
             Store.check(root, rows(root, [row(id: "hosts2", path: "~/.lagrange_hosts")]))

    assert failure =~ "store hosts2"
    assert failure =~ "~/.lagrange_hosts"
    assert failure =~ "$XDG_STATE_HOME/<package>/<repo-key>/"

    inside = row(id: "hosts2", path: "$XDG_STATE_HOME/fx/<repo-key>/hosts.json")
    assert Store.check(root, rows(root, [inside])) == []
  end

  @tag scenario: "coding-loop/FR-711/S2"
  test "an existing stamp is listed as legacy-path, not failed", %{tmp_dir: root} do
    shipped = rows(root, [])

    assert %{path: "_build/gatehouse_prepared"} = Enum.find(shipped, &(&1.id == "prepared"))
    assert Store.check(root, shipped) == []

    assert Enum.any?(
             Store.warnings(shipped),
             &(&1 =~ "store prepared (_build/gatehouse_prepared) is a legacy-path")
           )
  end
end
