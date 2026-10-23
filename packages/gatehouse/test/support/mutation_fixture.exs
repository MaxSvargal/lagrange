defmodule Gatehouse.MutationFixture do
  @moduledoc "The committed `mutation_project` fixture and the edits its tests make."

  @limits "lib/demo/limits.ex"
  @shapes "lib/demo/shapes.ex"
  @test "test/demo/limits_test.exs"

  def limits_path, do: @limits
  def shapes_path, do: @shapes
  def test_path, do: @test

  def opts(extra \\ []),
    do: Keyword.merge([timeout: 30_000, jobs: 2, env: [{"ERL_FLAGS", "+S 2"}]], extra)

  def write!(tag) do
    root = Gatehouse.Fixture.write!("mutation_project", "mutate-#{tag}")
    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["add", "-A"])

    git!(root, [
      "-c",
      "user.name=fixture",
      "-c",
      "user.email=fixture@example.com",
      "commit",
      "-q",
      "-m",
      "fixture"
    ])

    root
  end

  def edit!(root, path, from, to) do
    full = Path.join(root, path)
    body = File.read!(full)
    true = String.contains?(body, from)
    File.write!(full, String.replace(body, from, to, global: false))
  end

  def git!(root, args) do
    {out, 0} = System.cmd("git", args, cd: root, stderr_to_stdout: true)
    out
  end

  def line_of(root, path, text) do
    root
    |> Path.join(path)
    |> File.read!()
    |> String.split("\n")
    |> Enum.find_index(&String.contains?(&1, text))
    |> Kernel.+(1)
  end
end
