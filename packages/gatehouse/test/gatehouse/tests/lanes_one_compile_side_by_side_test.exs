defmodule Gatehouse.Tests.LanesOneCompileSideBySideTest do
  @moduledoc """
  `testing/FR-1338/S2`: two runs of the one-compile check started at once in
  one node keep their shell output apart, so the split modules run side by
  side.
  """
  # protects: testing/FR-1338
  # guards: a run of the split race check that reads the shell lines of a neighbouring run
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.OneCompileFixture, as: Fixture

  @moduletag timeout: 600_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A run in a process of its own with no caller, so `Mix.Shell.Process`
  # sends its lines to that process and not to the test.
  defp run_apart(root, prefix) do
    Task.async(fn ->
      Process.delete(:"$callers")
      Fixture.runs(Fixture.project!(root), 1..1, prefix)
    end)
  end

  defp shards_named(lines, prefix), do: Enum.filter(lines, &(&1 =~ prefix <> "app-"))

  @tag scenario: "testing/FR-1338/S2"
  test "testing/FR-1338/S2 runs side by side keep their output apart", %{tmp_dir: dir} do
    [a, b] = for name <- ~w(a b), do: Path.join(dir, name) |> tap(&File.mkdir_p!/1)

    [lines_a, lines_b] = Task.await_many([run_apart(a, "a-"), run_apart(b, "b-")], 600_000)

    assert [_ | _] = shards_named(lines_a, "a-"), Enum.join(lines_a, "\n")
    assert [_ | _] = shards_named(lines_b, "b-"), Enum.join(lines_b, "\n")
    assert shards_named(lines_a, "b-") == []
    assert shards_named(lines_b, "a-") == []
  end
end
