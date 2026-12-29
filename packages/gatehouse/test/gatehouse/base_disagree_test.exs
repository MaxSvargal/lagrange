defmodule Gatehouse.BaseDisagreeTest do
  @moduledoc "A precommit whose variables name two bases ends before its first step (`testing/FR-1556`)."
  # guards: Gatehouse.Base.disagreement/1
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.{Base, Config, Gates}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Gate do
    @moduledoc false
    def steps(_gate) do
      [
        %Gatehouse.Step{
          name: "first",
          run: fn _ ->
            send(List.last(Process.get(:"$callers")), :a_step_ran)
            :ok
          end,
          fix: {:edit, "x"}
        }
      ]
    end
  end

  setup %{tmp_dir: dir} do
    repo!(dir, %{".gatehouse.exs" => ~s([base_env: "SHOP_BASE_REF"]\n)})
    git!(dir, ["update-ref", "refs/remotes/origin/main", "HEAD"])
    Config.put_scoped(:root, dir)
    Config.put_scoped(:base_env, "origin/main")
    :ok
  end

  @tag scenario: "testing/FR-1556/S4"
  test "a precommit with two bases runs no step and names both" do
    Config.put_scoped(:env, %{"SHOP_BASE_REF" => "main"})

    error =
      assert_raise Mix.Error, ~r/refused before its first step/, fn ->
        Gates.main(:precommit, [gates: Gate], [])
      end

    assert error.message =~ "GATEHOUSE_BASE=origin/main"
    assert error.message =~ "SHOP_BASE_REF=main"
    refute_received :a_step_ran
  end

  @tag scenario: "testing/FR-1556/S4"
  test "one ref in both, or one variable alone, is one base", %{tmp_dir: dir} do
    Config.put_scoped(:env, %{"SHOP_BASE_REF" => "origin/main"})
    assert Base.disagreement(dir) == nil

    Config.put_scoped(:env, %{"SHOP_BASE_REF" => nil})
    assert Base.disagreement(dir) == nil

    Config.put_scoped(:env, %{"SHOP_BASE_REF" => "main"})
    Config.put_scoped(:base_env, :unset)
    assert Base.disagreement(dir) == nil
  end
end
