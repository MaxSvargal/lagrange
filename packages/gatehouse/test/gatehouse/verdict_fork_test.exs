defmodule Gatehouse.VerdictForkTest do
  @moduledoc "A precommit verdict is keyed on its tree and the base fork it judged (`coding-loop/FR-10399`)."
  # guards: Gatehouse.Verdicts
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "coding-loop/FR-10399/S2"
  test "a recorded precommit pass holds for its fork only", %{tmp_dir: dir} do
    repo!(dir, %{"a.txt" => "a\n"})
    git!(dir, ["checkout", "-q", "-b", "work"])
    put!(dir, "b.txt", "b\n")
    git!(dir, ["add", "."])
    git!(dir, ["commit", "-q", "-m", "b"])
    git!(dir, ["branch", "other"])

    :ok = Gatehouse.Verdicts.record(dir, %{tree: "t1", gate: "precommit", status: "ok"})

    assert %{"status" => "ok"} = Gatehouse.Verdicts.fetch(dir, "t1", "precommit")

    assert Gatehouse.Base.with_ref("other", fn ->
             Gatehouse.Verdicts.fetch(dir, "t1", "precommit")
           end) == nil
  end
end
