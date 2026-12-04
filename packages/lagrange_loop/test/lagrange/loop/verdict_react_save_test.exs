defmodule Lagrange.Loop.VerdictReactSaveTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.VerdictReact

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  test "writers of one state file at once each leave it whole", %{tmp_dir: dir} do
    path = Path.join(dir, "react/state.json")
    states = for n <- 1..20, do: %{"acted" => %{"n" => n}, "waiting" => %{}, "lanes" => %{}}

    results =
      states
      |> Task.async_stream(&VerdictReact.save!(path, &1), max_concurrency: 20, ordered: false)
      |> Enum.to_list()

    assert Enum.all?(results, &(&1 == {:ok, :ok}))
    assert VerdictReact.state(path) in states
    assert File.ls!(Path.dirname(path)) == ["state.json"]
  end
end
