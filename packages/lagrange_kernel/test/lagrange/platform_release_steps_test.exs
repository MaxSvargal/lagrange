defmodule Lagrange.Platform.Release.StepsTest do
  @moduledoc """
  A product's release takes its `COMMIT` and its seed removal from the kernel
  (`deployment/FR-517`, `deployment/FR-020/S1`).
  """
  use ExUnit.Case, async: true

  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Platform.Release.Steps

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @git_env [{"GIT_DIR", nil}, {"GIT_WORK_TREE", nil}, {"GIT_INDEX_FILE", nil}]

  defp git(dir, args) do
    {out, 0} =
      System.cmd(
        "git",
        ["-c", "user.name=fixture", "-c", "user.email=fixture@example.com" | args],
        cd: dir,
        env: @git_env,
        stderr_to_stdout: true
      )

    String.trim(out)
  end

  defp checkout(dir) do
    product = Path.join(dir, "shop")
    File.mkdir_p!(product)
    File.write!(Path.join(product, "mix.exs"), "# shop\n")
    git(product, ["init", "--quiet"])
    git(product, ["add", "mix.exs"])
    git(product, ["commit", "--quiet", "-m", "shop"])
    {product, git(product, ["rev-parse", "HEAD"])}
  end

  defp release(dir) do
    path = Path.join(dir, "rel/shop")
    File.mkdir_p!(path)
    %Mix.Release{name: :shop, path: path}
  end

  @tag subject: "deployment/FR-517/S1"
  test "the variable wins over the checkout", %{tmp_dir: dir} do
    {product, _a} = checkout(dir)
    b = String.duplicate("b", 40)
    with_env(LAGRANGE_RELEASE_COMMIT: b)

    release = Steps.write_commit(release(dir), product)

    assert File.read!(Path.join(release.path, "COMMIT")) == b <> "\n"
    assert Lagrange.Platform.Release.commit(release.path) == b
  end

  @tag subject: "deployment/FR-517/S2"
  test "the checkout names the commit when the variable is unset", %{tmp_dir: dir} do
    {product, a} = checkout(dir)
    with_env(LAGRANGE_RELEASE_COMMIT: nil)

    release = Steps.write_commit(release(dir), product)

    assert Lagrange.Platform.Release.commit(release.path) == a
  end

  @tag subject: "deployment/FR-517/S3"
  test "no source gives unknown", %{tmp_dir: dir} do
    outside = Path.join(System.tmp_dir!(), "fr517_#{System.unique_integer([:positive])}")
    File.mkdir_p!(outside)
    on_exit(fn -> File.rm_rf!(outside) end)
    with_env(LAGRANGE_RELEASE_COMMIT: "")

    assert %Mix.Release{} = release = Steps.write_commit(release(dir), outside)
    assert Lagrange.Platform.Release.commit(release.path) == "unknown"
  end

  @tag subject: "deployment/FR-517/S4"
  test "only the seeds leave the release", %{tmp_dir: dir} do
    release = release(dir)
    repo = Path.join(release.path, "lib/shop-0.1.0/priv/repo")
    migrations = for n <- 1..2, do: Path.join(repo, "migrations/2026010100000#{n}_step.exs")
    for file <- [Path.join(repo, "seeds.exs") | migrations], do: write(file)

    release |> Steps.strip_seeds() |> Steps.write_commit(dir)

    assert Path.wildcard(Path.join(release.path, "**/seeds.exs")) == []
    assert Enum.all?(migrations, &File.regular?/1)
  end

  defp write(path) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "# fixture\n")
  end
end
