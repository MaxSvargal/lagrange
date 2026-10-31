defmodule Ops.CanaryTest do
  @moduledoc "`mix lagrange.canary` builds each product at the Lagrange checkout and reports it (`testing/FR-295`)."
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @mix """
  defmodule Fixture.MixProject do
    use Mix.Project

    def project, do: [app: :fixture, version: "0.0.0", aliases: [precommit: ["compile"]]]
  end
  """

  @lib """
  defmodule Fixture do
    @marker Path.join(System.fetch_env!("LAGRANGE_PATH"), "marker")
    @external_resource @marker
    @contents File.read!(@marker)
    def contents, do: @contents
  end
  """

  defp repo(dir, files) do
    for {path, text} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), text)
    end

    for args <- [
          ["init", "--quiet", "--initial-branch=main"],
          ["add", "-A"],
          ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "--quiet", "-m", "fixture"]
        ],
        do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

    {sha, 0} = System.cmd("git", ["rev-parse", "--short", "HEAD"], cd: dir)
    String.trim(sha)
  end

  defp lagrange(tmp, files) do
    product = Path.join(tmp, "product")
    lagrange = Path.join(tmp, "lagrange")
    repo(product, %{"mix.exs" => @mix, "lib/fixture.ex" => @lib, ".gitignore" => "/_build/\n"})
    canary = inspect(%{fixture: [git: product, ref: "main"]})

    commit =
      repo(lagrange, Map.merge(files, %{"ops/canary.exs" => canary, ".gitignore" => "/tmp/\n"}))

    {lagrange, commit}
  end

  @tag subject: "testing/FR-295/S1"
  test "a product the checkout breaks is reported with its failing step and the commit, and the step passes",
       %{tmp_dir: tmp} do
    {lagrange, commit} = lagrange(tmp, %{})

    assert Ops.Canary.report(lagrange) == :ok
    assert_received {:mix_shell, :info, [report]}
    assert report =~ "canary: fail fixture compile (lagrange #{commit})"
    assert report =~ "marker"
  end

  @tag subject: "testing/FR-295/canary-waits-for-package-surface"
  test "the canary's clones never change under package_surface" do
    steps = Ops.Gates.list(:prepush)
    canary = Enum.find(steps, &(&1.name == "canary"))

    assert Enum.any?(steps, &(&1.name == "package_surface"))
    assert "package_surface" in canary.after
  end

  @tag subject: "testing/FR-295/S2"
  test "a product that builds prints one ok line", %{tmp_dir: tmp} do
    {lagrange, commit} = lagrange(tmp, %{"marker" => "here"})
    results = Ops.Canary.run(Ops.Canary.products(lagrange), lagrange, Path.join(tmp, "canary"))

    assert Enum.map(results, &Ops.Canary.line/1) == ["ok fixture precommit (lagrange #{commit})"]

    assert [%{"status" => "ok", "product" => "fixture"}] =
             results |> JSON.encode!() |> JSON.decode!()
  end
end
