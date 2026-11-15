defmodule Gatehouse.PassImportRecordsTest do
  @moduledoc "A host pass travels with the records patch that took SHA to the proved tree; importing it commits the patch alone (`coding-loop/FR-389`)."
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Gatehouse.{Gates, PassImport}

  @remote %{target: "builder", path: "/srv/checkout"}
  @record "openspec/changes/c/rehearsal.txt"
  @runner "packages/lagrange_loop/lib/lagrange/loop/runner.ex"

  setup %{tmp_dir: repo} do
    git = fn args ->
      {out, 0} =
        System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | args],
          cd: repo,
          stderr_to_stdout: true
        )

      String.trim(out)
    end

    put = fn rel, text ->
      File.mkdir_p!(Path.dirname(Path.join(repo, rel)))
      File.write!(Path.join(repo, rel), text)
    end

    put.(".gitignore", "_build/\n")
    put.(@record, "tree: old\n")
    put.(@runner, "defmodule Runner, do: nil\n")
    put.("packages/pkg/surface.baseline", "dead Pkg.gone/0\ndead Pkg.kept/0\n")

    put.(
      ".gatehouse.exs",
      "[bookkeeping: [kinds: [package_surface: [\"**/surface.baseline\"]]]]\n"
    )

    for args <- [~w(init -q -b main), ~w(config user.email t@t), ~w(config user.name T)],
        do: git.(args)

    for args <- [~w(add -A), ~w(commit -q -m base)], do: git.(args)
    sha = git.(~w(rev-parse HEAD))
    %{git: git, put: put, sha: sha}
  end

  # The patch the host's derive phase writes: `edits` applied on SHA, as
  # `git diff --binary`, and the tree it proved; the checkout is put back.
  defp derive(repo, git, put, edits) do
    Enum.each(edits, fn {rel, text} -> put.(rel, text) end)
    patch = git.(~w(diff --binary)) <> "\n"
    git.(~w(add -A))
    tree = git.(~w(write-tree))
    git.(~w(reset -q --hard))
    file = Path.join(repo, "_build/prepush-x.records.patch")
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, patch)
    {file, tree}
  end

  defp remote_with(text),
    do: fn "builder", "/srv/checkout/_build/prepush.passed" -> {:ok, text} end

  test "the patch is committed alone on SHA and the pass is imported for that commit", %{
    tmp_dir: repo,
    git: git,
    put: put,
    sha: sha
  } do
    {patch, tree} =
      derive(repo, git, put, %{
        @record => "tree: new\n",
        "packages/pkg/surface.baseline" => "dead Pkg.kept/0\n"
      })

    runner = remote_with("prepush\t#{sha}\t#{tree}\n")

    assert {:ok, message} =
             PassImport.import_pass("prepush", sha, @remote, repo, runner: runner, patch: patch)

    new = git.(~w(rev-parse HEAD))
    assert message =~ new
    assert git.(~w(rev-parse HEAD^)) == sha
    assert git.(~w(rev-parse HEAD^{tree})) == tree
    assert git.(~w(log -1 --format=%s)) == "Derive gate records for #{String.slice(sha, 0, 9)}"
    assert git.(~w[log -1 --format=%(trailers:key=Records-For,valueonly)]) == sha

    assert git.(~w(diff --name-only HEAD^ HEAD)) |> String.split("\n") |> Enum.sort() ==
             ["openspec/changes/c/rehearsal.txt", "packages/pkg/surface.baseline"]

    assert Gates.passed?(:prepush, new, repo)
    assert git.(~w(status --porcelain)) == ""
  end

  test "the shipped commit hooks accept the records commit, which has no Change: trailer", %{
    tmp_dir: repo,
    git: git,
    put: put,
    sha: sha
  } do
    git.(["config", "core.hooksPath", Gatehouse.Githooks.dir()])
    git.(~w(switch -q -c lane))
    {patch, tree} = derive(repo, git, put, %{@record => "tree: new\n"})
    runner = remote_with("prepush\t#{sha}\t#{tree}\n")

    assert {:ok, _message} =
             PassImport.import_pass("prepush", sha, @remote, repo, runner: runner, patch: patch)

    assert git.(~w(rev-parse HEAD^)) == sha
    assert git.(~w(rev-parse HEAD^{tree})) == tree
    assert git.(~w[log -1 --format=%(trailers:key=Change,valueonly)]) == ""
  end

  @tag scenario: "coding-loop/FR-389/S3"
  test "a patch outside the records is refused naming the path, with nothing committed", %{
    tmp_dir: repo,
    git: git,
    put: put,
    sha: sha
  } do
    {patch, tree} =
      derive(repo, git, put, %{
        @record => "tree: new\n",
        @runner => "defmodule Runner, do: :changed\n"
      })

    runner = remote_with("prepush\t#{sha}\t#{tree}\n")

    assert {:error, message} =
             PassImport.import_pass("prepush", sha, @remote, repo, runner: runner, patch: patch)

    assert message =~ "runner.ex"
    refute message =~ "rehearsal.txt"
    assert git.(~w(rev-parse HEAD)) == sha
    assert git.(~w(status --porcelain)) == ""
    refute File.exists?(Gates.ledger(:prepush, repo))
  end

  test "a remote row of another tree than SHA with the patch is refused before any commit", %{
    tmp_dir: repo,
    git: git,
    put: put,
    sha: sha
  } do
    {patch, _tree} = derive(repo, git, put, %{@record => "tree: new\n"})
    runner = remote_with("prepush\t#{sha}\t#{String.duplicate("d", 40)}\n")

    assert {:error, message} =
             PassImport.import_pass("prepush", sha, @remote, repo, runner: runner, patch: patch)

    assert message =~ "another tree"
    assert git.(~w(rev-parse HEAD)) == sha
    refute File.exists?(Gates.ledger(:prepush, repo))
  end
end
