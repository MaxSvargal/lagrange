defmodule Lagrange.Loop.PinDepsGetTest do
  # protects: the watch's deps.get on a moved pin fetches into the checkout's
  # own deps/, which its toolchain mix boots on, never through a loop host's
  # lagrange-mix.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Pin

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp toolchain!(dir, files) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- files do
      path = Path.join(bin, name)
      File.write!(path, "#!/bin/sh\n" <> body)
      File.chmod!(path, 0o755)
    end

    {bin, Path.join([dir, "lib", "elixir"])}
  end

  @tag scenario: "coding-loop/FR-2236/S3"
  test "deps.get on a moved pin runs the toolchain mix in the checkout", %{tmp_dir: dir} do
    root = Path.join(dir, "product")
    File.mkdir_p!(root)
    calls = Path.join(dir, "mix.calls")

    {_bin, lib} =
      toolchain!(dir, [
        {"mix", "printf '%s %s\\n' \"$PWD\" \"$*\" >> #{calls}\n"},
        {"elixir", "exit 0\n"}
      ])

    assert Pin.deps_get(root, lib) == :ok
    assert File.read!(calls) == "#{root} deps.get\n"
  end

  @tag scenario: "coding-loop/FR-2236/S3"
  test "with no toolchain mix, deps.get fails naming the directory", %{tmp_dir: dir} do
    root = Path.join(dir, "product")
    File.mkdir_p!(root)
    {bin, lib} = toolchain!(dir, [{"elixir", "exit 0\n"}])

    assert {:error, reason} = Pin.deps_get(root, lib)
    assert reason =~ bin
  end
end
