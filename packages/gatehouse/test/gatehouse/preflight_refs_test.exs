defmodule Gatehouse.PreflightRefsTest do
  @moduledoc """
  `testing/FR-1557`: the preflight names refs that point at blobs or trees,
  which git's gc cannot parse, and the one command that removes them.
  """
  # protects: a clone whose hand-fetched claim blobs make every commit's
  # automatic gc fail, with nothing in the clone naming the refs.
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, GitFixture, Preflight}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gib 1024 * 1024 * 1024

  setup %{tmp_dir: dir} do
    Config.put_scoped(:heavy_port, Gatehouse.Ports.heavy_port())
    Config.put_scoped(:disk_floor_env, :unset)
    Config.put_scoped(:root, dir)
    Config.put_scoped(:docker_free_bytes, {:ok, 100 * @gib})

    GitFixture.repo!(dir, %{"a.txt" => "a\n"})
    {:ok, dir: dir}
  end

  defp git!(dir, args), do: dir |> GitFixture.git!(args) |> String.trim()

  defp blob!(dir, body) do
    file = Path.join(dir, "blob-#{System.unique_integer([:positive])}")
    File.write!(file, body)
    sha = git!(dir, ["hash-object", "-w", file])
    File.rm!(file)
    sha
  end

  defp claims!(dir, names) do
    for name <- names,
        do: git!(dir, ["update-ref", "refs/remotes/claims/#{name}", blob!(dir, name)])
  end

  defp preflight(dir), do: Preflight.run(root: dir, free: 40 * @gib)

  defp refs_lines({:gaps, lines}), do: Enum.filter(lines, &(&1 =~ "stray refs"))
  defp refs_lines({:ok, _line}), do: []

  defp refs(dir), do: git!(dir, ["for-each-ref", "--format=%(refname)"])

  @tag scenario: "testing/FR-1557/S1"
  test "claim blobs fetched into remotes are one gap with the delete command", %{dir: dir} do
    claims!(dir, ~w(a b))
    before = refs(dir)

    result = preflight(dir)

    assert {:gaps, [head | _]} = result
    assert head =~ "no step ran"
    assert [line] = refs_lines(result)
    assert line =~ "2 stray refs point at blobs or trees"
    assert line =~ "refs/remotes/claims/a, refs/remotes/claims/b"

    assert line =~
             "fix: git for-each-ref --format='delete %(refname)' refs/remotes/claims | git update-ref --stdin"

    assert refs(dir) == before
    assert before =~ "refs/remotes/claims/a"
  end

  @tag scenario: "testing/FR-1557/S2"
  test "the named command clears the gap and gc parses every ref", %{dir: dir} do
    claims!(dir, ~w(a b))
    [line] = refs_lines(preflight(dir))
    [_, command] = String.split(line, "fix: ", parts: 2)

    {_, 0} = System.cmd("sh", ["-c", command], cd: dir, stderr_to_stdout: true)

    assert refs_lines(preflight(dir)) == []
    {out, _} = System.cmd("git", ["gc", "-q"], cd: dir, stderr_to_stdout: true)
    refute out =~ "is a blob, not a commit"
  end

  @tag scenario: "testing/FR-1557/S2"
  test "two stray prefixes are both named and both cleared", %{dir: dir} do
    git!(dir, ["update-ref", "refs/claims/x", blob!(dir, "x")])
    git!(dir, ["update-ref", "refs/remotes/claims/y", blob!(dir, "y")])

    [line] = refs_lines(preflight(dir))
    assert line =~ "2 stray refs"
    [_, command] = String.split(line, "fix: ", parts: 2)
    assert command =~ "refs/claims"
    assert command =~ "refs/remotes/claims"

    {_, 0} = System.cmd("sh", ["-c", command], cd: dir, stderr_to_stdout: true)

    assert refs_lines(preflight(dir)) == []
    {out, _} = System.cmd("git", ["gc", "-q"], cd: dir, stderr_to_stdout: true)
    refute out =~ "is a blob, not a commit"
  end

  @tag scenario: "testing/FR-1557/S3"
  test "a tag on a blob and a branch on a commit are left alone", %{dir: dir} do
    git!(dir, ["tag", "on-blob", blob!(dir, "tagged")])
    git!(dir, ["branch", "topic"])

    assert refs_lines(preflight(dir)) == []
  end

  @tag scenario: "testing/FR-1557/S4"
  test "preflight: [refs: false] skips the check and says so", %{dir: dir} do
    claims!(dir, ~w(a b))
    File.write!(Path.join(dir, ".gatehouse.exs"), "[preflight: [refs: false]]\n")

    result = preflight(dir)

    assert refs_lines(result) == []

    case result do
      {:ok, line} -> assert line =~ "refs (preflight: [refs: false] in .gatehouse.exs)"
      {:gaps, _} -> :ok
    end
  end
end
