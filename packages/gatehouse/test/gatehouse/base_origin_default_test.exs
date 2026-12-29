defmodule Gatehouse.BaseOriginDefaultTest do
  @moduledoc "The default base is the origin default branch, the local `main` only without one (`testing/FR-1556`)."
  # guards: Gatehouse.Base
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.{Base, Config}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    Config.put_scoped(:base_env, :unset)
    repo!(dir, %{"a.txt" => "a"})
    :ok
  end

  # `origin/main` one commit ahead of the local `main`, HEAD on a lane cut from it.
  defp stale_main!(dir) do
    git!(dir, ["checkout", "-q", "-b", "lane"])
    put!(dir, "b.txt", "b")
    commit!(dir, "landed elsewhere")
    git!(dir, ["update-ref", "refs/remotes/origin/main", "HEAD"])
  end

  @tag scenario: "testing/FR-1556/S1"
  test "a stale local main is not the base", %{tmp_dir: dir} do
    stale_main!(dir)

    assert Base.resolve(dir) == {"origin/main", :default}
    assert Base.changes(dir, Base.ref(dir)) == {:ok, []}
  end

  @tag scenario: "testing/FR-1556/S1"
  test "origin/HEAD names a default branch that is not main", %{tmp_dir: dir} do
    stale_main!(dir)
    git!(dir, ["update-ref", "refs/remotes/origin/develop", "HEAD"])
    git!(dir, ["symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/develop"])

    assert Base.resolve(dir) == {"origin/develop", :default}

    git!(dir, ["update-ref", "-d", "refs/remotes/origin/develop"])
    assert Base.resolve(dir) == {"origin/main", :default}
  end

  @tag scenario: "testing/FR-1556/S2"
  test "a repository with no remote takes the local main", %{tmp_dir: dir} do
    git!(dir, ["checkout", "-q", "-b", "lane"])
    put!(dir, "b.txt", "b")

    assert Base.resolve(dir) == {"main", :default}
    assert Base.changes(dir, Base.ref(dir)) == {:ok, [{:added, "b.txt"}]}
  end

  @tag scenario: "testing/FR-1556/S3"
  test "GATEHOUSE_BASE wins over the default, and the setting too", %{tmp_dir: dir} do
    stale_main!(dir)
    Config.put_scoped(:base_env, "origin/release")
    assert Base.resolve(dir) == {"origin/release", :env}

    Config.put_scoped(:base_env, :unset)
    put!(dir, ".gatehouse.exs", ~s([base: "main"]))
    assert Base.resolve(dir) == {"main", :config}
  end
end
