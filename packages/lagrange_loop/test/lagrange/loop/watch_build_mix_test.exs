defmodule Lagrange.Loop.WatchBuildMixTest do
  # protects: coding-loop/FR-2358 the watch's boot build and its code follow
  # compile with the toolchain mix of the running Elixir, never a loop host's
  # lagrange-mix first on PATH, whose fallback slot runs at the lowest priority.
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.OpenSpec.Land.Store
  alias Lagrange.Loop.ProductBuild

  defmodule Units do
    @moduledoc false
    def turns(_root, _opts), do: 0
    def run(_argv, _opts), do: {"", 0}
  end

  defp bin!(dir, name, files) do
    bin = Path.join([dir, name, "bin"])
    File.mkdir_p!(bin)

    for {file, body} <- files do
      path = Path.join(bin, file)
      File.write!(path, "#!/bin/sh\n" <> body)
      File.chmod!(path, 0o755)
    end

    bin
  end

  defp toolchain!(dir, calls) do
    bin =
      bin!(dir, "toolchain", [
        {"mix", "printf 'toolchain %s\\n' \"$*\" >> #{calls}\n"},
        {"elixir", "exit 0\n"}
      ])

    Path.expand("../lib/elixir", bin)
  end

  defp wrapper!(dir, calls),
    do: bin!(dir, "wrapper", [{"mix", "printf 'wrapper %s\\n' \"$*\" >> #{calls}\n"}])

  @tag scenario: "coding-loop/FR-2358/S1"
  test "the boot build runs the toolchain mix in the checkout", %{dir: dir} do
    root = repo!(dir, %{})
    calls = Path.join(dir, "mix.calls")

    assert ProductBuild.ensure(root, elixir_lib: toolchain!(dir, calls)) == :ok
    assert File.read!(calls) == "toolchain compile\n"
  end

  @tag scenario: "coding-loop/FR-2358/S1"
  test "the code follow compiles with the toolchain mix, not the wrapper on PATH", %{dir: dir} do
    root = repo!(dir, %{})
    a = commit(root, "HEAD")
    write!(root, "packages/lagrange_loop/lib/x.ex", "landed\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "land"])
    b = commit(root, "main")
    git!(root, ["checkout", "-q", "--detach", a])
    git!(root, ["update-ref", "refs/remotes/origin/green", b])
    Store.log(Store.dir(root), %{"branch" => "loop/x", "outcome" => "landed", "merge" => b})
    calls = Path.join(dir, "mix.calls")

    tick(root,
      code_follow: [
        units: Units,
        elixir_lib: toolchain!(dir, calls),
        path: wrapper!(dir, calls) <> ":" <> System.get_env("PATH", "")
      ]
    )

    assert commit(root, "HEAD") == b
    assert File.read!(calls) == "toolchain compile\n"
  end
end
