# protects: coding-loop/FR-351 one rehearsal turn serves every change on one lib tree
defmodule Lagrange.Loop.RehearsalOnceTest do
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Stand.ReplayCli

  @changes ~w(alpha bravo charlie)

  # A checkout with three open changes whose rehearsal.txt names an older
  # lib tree, and one change with no rehearsal.txt that --stale leaves out.
  defp checkout!(dir) do
    root = Path.join(dir, "checkout")
    write!(root, "packages/lagrange_loop/lib/a.ex", "defmodule A, do: nil\n")

    for name <- @changes,
        do:
          write!(
            root,
            "openspec/changes/#{name}/rehearsal.txt",
            "tree: old\noutcome: converged\n"
          )

    write!(root, "openspec/changes/none/tasks.md", "- [ ] 1.1 Do\n")
    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["add", "-A"])
    git!(root, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "base"])
    root
  end

  # The agent CLI: `--version` and `auth status` answer, every other call is one
  # replayed turn whose start the replay directory counts.
  defp cli!(dir, turns) do
    replay = Path.join(dir, "replay")
    executable = ReplayCli.install!(replay, turns)
    path = Path.join(dir, "fake-claude")

    File.write!(path, """
    #!/bin/sh
    if [ "$1" = "--version" ]; then echo '2.1.0 (Claude Code)'; exit 0; fi
    if [ "$1" = "auth" ]; then echo '{"loggedIn": true}'; exit 0; fi
    exec #{executable} "$@"
    """)

    File.chmod!(path, 0o755)
    {path, replay}
  end

  defp starts(replay) do
    case File.read(Path.join(replay, "count")) do
      {:ok, n} -> String.to_integer(String.trim(n))
      {:error, _} -> 0
    end
  end

  defp rehearse!(root, cli) do
    File.cd!(root, fn ->
      ExUnit.CaptureIO.capture_io(fn ->
        Mix.Tasks.Lagrange.Loop.run([
          "rehearse",
          "--stale",
          "--agent-cli",
          cli,
          "--model",
          "haiku"
        ])
      end)
    end)
  end

  defp record(root, name),
    do: File.read!(Path.join(root, "openspec/changes/#{name}/rehearsal.txt"))

  @tag scenario: "coding-loop/FR-351/S1"
  test "three stale changes are rehearsed by one turn", %{dir: dir} do
    root = checkout!(dir)
    tree = String.trim(git!(root, ["rev-parse", "HEAD:packages/lagrange_loop/lib"]))

    {cli, replay} =
      cli!(dir, [
        ReplayCli.turn("s1", "wrote lib/a.ex", write: %{"lib/a.ex" => "defmodule A do end\n"})
      ])

    rehearse!(root, cli)

    assert starts(replay) == 1
    [first | rest] = Enum.map(@changes, &record(root, &1))
    assert first =~ ~r/^tree: #{tree}$/m
    assert first =~ ~r/^outcome: converged$/m
    assert Enum.all?(rest, &(&1 == first))
    refute File.exists?(Path.join(root, "openspec/changes/none/rehearsal.txt"))
  end

  @tag scenario: "coding-loop/FR-351/S2"
  test "a turn that does not converge writes no record and names every change", %{dir: dir} do
    root = checkout!(dir)
    {cli, _replay} = cli!(dir, [])

    error = assert_raise Mix.Error, fn -> rehearse!(root, cli) end

    for name <- @changes do
      assert error.message =~ name
      assert record(root, name) == "tree: old\noutcome: converged\n"
    end
  end
end
