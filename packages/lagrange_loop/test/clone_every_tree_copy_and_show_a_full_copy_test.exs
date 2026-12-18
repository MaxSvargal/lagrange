# guards: coding-loop/FR-10237 a tree copy asks for a clone first and falls back to a plain copy; coding-loop/FR-10238 a full copy under the loop root is a doctor warning
defmodule CloneEveryTreeCopyAndShowAFullCopyTest do
  use Lagrange.Loop.Case, async: true

  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Loop.{Preflight, TaskGate}

  # A `cp` on PATH that logs its arguments, refuses the flags in `refuse` (leaving a
  # partial target behind) and stands for a reflink file system by dropping
  # `--reflink=always` when `clones` is set.
  defp shim(dir, name, refuse: refuse, clones: clones) do
    bin = Path.join(dir, name)
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "cp"), """
    #!/bin/sh
    echo "$*" >> "#{bin}/cp.log"
    for a in "$@"; do last=$a; done
    for a in "$@"; do case "$a" in #{refuse}) mkdir -p "$last/partial"; exit 1;; esac; done
    #{if clones, do: ~S(for a; do shift; [ "$a" = --reflink=always ] || set -- "$@" "$a"; done), else: ""}
    exec "#{System.find_executable("cp")}" "$@"
    """)

    File.chmod!(Path.join(bin, "cp"), 0o755)
    bin
  end

  defp tree(dir) do
    from = Path.join(dir, "from")
    File.mkdir_p!(Path.join(from, "lib"))
    File.write!(Path.join(from, "lib/a.beam"), "a")
    from
  end

  @tag scenario: "coding-loop/FR-10237/S1"
  test "a task gate's snapshot asks cp for a clone before any plain copy", %{dir: dir} do
    bin = shim(dir, "bin", refuse: "--never", clones: false)
    with_env(%{"PATH" => bin <> ":" <> System.get_env("PATH", "")})

    root = repo!(dir, %{})
    File.mkdir_p!(Path.join(root, "_build/test/lib/a"))
    File.write!(Path.join(root, "_build/test/lib/a/a.beam"), "a")
    TaskGate.snapshot(root, String.trim(git!(root, ["rev-parse", "HEAD"])))

    [first | _] = bin |> Path.join("cp.log") |> File.read!() |> String.split("\n", trim: true)
    flag = if match?({:unix, :darwin}, :os.type()), do: "-c", else: "--reflink=auto"
    assert String.starts_with?(first, flag <> " -p -R ")
    if flag != "-c", do: refute(first =~ ~r/(^| )-c( |$)/)
  end

  @tag scenario: "coding-loop/FR-10237/S2"
  test "a refused clone leaves no partial target and the plain copy holds the tree", %{dir: dir} do
    bin = shim(dir, "bin", refuse: "-c|--reflink*", clones: false)
    from = tree(dir)
    to = Path.join(dir, "to")

    assert {_, 0} = Gatehouse.Clone.copy(from, to, cp: Path.join(bin, "cp"))
    assert File.read!(Path.join(to, "lib/a.beam")) == "a"
    refute File.exists?(Path.join(to, "partial"))
  end

  defp copies(dir, bin) do
    root = Path.join(dir, "_loop")
    File.mkdir_p!(root)
    checkout = repo!(dir, %{})

    %{
      root: checkout,
      base: "main",
      config: Lagrange.Loop.Config.load(checkout),
      env: %{"PATH" => bin},
      copy_root: root
    }
    |> Preflight.machine(database: fn -> :ok end)
    |> List.keyfind("copies", 0)
  end

  @tag scenario: "coding-loop/FR-10238/S1"
  test "the doctor warns that copies under the loop root are full copies", %{dir: dir} do
    bin = shim(dir, "bin", refuse: "-c|--reflink=always", clones: false)

    assert {"copies", {:warning, [finding]}} = copies(dir, bin)
    assert finding =~ "copies are full copies on "
    assert finding =~ Path.join(dir, "_loop")
    refute File.ls!(Path.join(dir, "_loop")) |> Enum.any?(&(&1 =~ "probe"))
  end

  @tag scenario: "coding-loop/FR-10238/S2"
  test "the doctor says nothing of copies where they clone", %{dir: dir} do
    bin = shim(dir, "bin", refuse: "--never", clones: true)
    assert {"copies", :ok} = copies(dir, bin)
  end
end
