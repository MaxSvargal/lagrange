defmodule Lagrange.Loop.SizedClosesTest do
  # protects: coding-loop/FR-052 the history a task's estimate falls back on is
  # the repository's last 200 closed tasks that record a size, newest first.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.Event

  defp event!(root, kind, data),
    do: Ash.create!(Event, %{repo_root: root, kind: kind, data: data}, action: :record)

  test "the closed events of one repository with a size, newest first, at most 200", %{dir: dir} do
    for n <- 1..205, do: event!(dir, "closed", %{"size" => n * 100})
    event!(dir, "closed", %{"size" => 0})
    event!(dir, "closed", %{"size" => nil})
    event!(dir, "closed", %{})
    event!(dir, "turn", %{"size" => 999})
    event!(Path.join(dir, "other"), "closed", %{"size" => 999})

    sizes =
      Event
      |> Ash.Query.for_read(:sized_closes_in_repo, %{repo_root: dir})
      |> Ash.read!()
      |> Enum.map(& &1.data["size"])

    assert length(sizes) == 200
    assert hd(sizes) == 20_500
    assert List.last(sizes) == 600
  end
end
