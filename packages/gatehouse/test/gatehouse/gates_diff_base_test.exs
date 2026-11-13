defmodule Gatehouse.GatesDiffBaseTest do
  @moduledoc "`verification/FR-1172`: precommit scopes its steps by what the work changed since it left the base."
  # guards: Gatehouse.Gates
  # Sync: app_env -- the `:root` override is global.
  use ExUnit.Case, async: false

  import Gatehouse.GitFixture

  alias Gatehouse.{Config, Gates, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    repo!(dir, %{"lib/a.ex" => "a\n", "docs/readme.md" => "r\n"})
    git!(dir, ["checkout", "-q", "-b", "work"])
    put!(dir, "lib/a.ex", "b\n")
    commit!(dir, "work")
    Config.put_override(:root, dir)
    on_exit(fn -> Config.delete_override(:root) end)
    :ok
  end

  defp status(paths) do
    step = %Step{name: "scoped", paths: paths, run: fn _ -> :ok end, fix: {:edit, "x"}}
    [result] = Gates.run([step], changed: :diff)
    result.status
  end

  @tag scenario: "verification/FR-1172/S1"
  test "a committed change on a clean tree runs the step it touches" do
    assert Gates.changed() == ["lib/a.ex"]
    assert status(["lib/**"]) == :ok
  end

  @tag scenario: "verification/FR-1172/S2"
  test "what the base gained after the work left it leaves the step unaffected", %{tmp_dir: dir} do
    git!(dir, ["checkout", "-q", "main"])
    put!(dir, "docs/a.md", "a\n")
    commit!(dir, "main gains a doc")
    git!(dir, ["checkout", "-q", "work"])

    assert status(["docs/**"]) == :unaffected
    assert status(["lib/**"]) == :ok
  end
end
