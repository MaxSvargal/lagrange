defmodule Lagrange.Loop.RehearseTest do
  # protects: a rehearsal runs one real coder turn on a scratch repository and
  # writes the CLI version, the model, the tree it ran on and the status
  # lines a person reads.
  use Lagrange.Loop.Case, async: false

  @tag :integration_cli
  @tag timeout: 600_000
  @tag scenario: "coding-loop/FR-246/S3"
  test "a rehearsal runs one real turn and records its status lines", %{dir: dir} do
    root = Path.join(dir, "checkout")
    write!(root, "packages/lagrange_loop/lib/a.ex", "defmodule A, do: nil\n")
    write!(root, "openspec/changes/c/tasks.md", "- [ ] 1.1 Do\n")
    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["add", "-A"])
    git!(root, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "base"])
    tree = String.trim(git!(root, ["rev-parse", "HEAD:packages/lagrange_loop/lib"]))

    assert {:ok, :converged, path} =
             Lagrange.Loop.Rehearsal.run(root, "c",
               model: "haiku",
               scratch: Path.join(dir, "scratch")
             )

    text = File.read!(path)
    assert path == Path.join(root, "openspec/changes/c/rehearsal.txt")
    assert text =~ ~r/^cli: \d+\.\d+\.\d+/m
    assert text =~ ~r/^model: haiku$/m
    assert text =~ ~r/^tree: #{tree}$/m
    assert text =~ ~r/^  .*: 1 closed \["1\.1"\].*peak \d+, budget 220000/m
  end
end
