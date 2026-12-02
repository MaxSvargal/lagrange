defmodule Gatehouse.GeneratedTest do
  @moduledoc "A hand edit to a generated file fails the gate (`testing/FR-1007`)."
  # The fake writer is found on PATH, which is one per VM.
  use ExUnit.Case, async: false

  alias Gatehouse.{Generated, GitFixture}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @lock "docker/sandbox-prewarm/mix.lock"
  @writer "mix lagrange_gen.prewarm.lock --write"
  @written ~s(%{"ecto": {:hex, :ecto, "3.14.3", "abc", [:mix], [], "hexpm", "def"}}\n)

  setup %{tmp_dir: tmp} do
    bin = Path.join(tmp, "bin")
    File.mkdir_p!(bin)
    mix = Path.join(bin, "mix")
    File.write!(mix, "#!/bin/sh\nprintf '%s' '#{@written}' > #{@lock}\n")
    File.chmod!(mix, 0o755)

    path = System.get_env("PATH")
    System.put_env("PATH", bin <> ":" <> path)
    on_exit(fn -> System.put_env("PATH", path) end)

    root = Path.join(tmp, "repo")
    File.mkdir_p!(root)

    GitFixture.repo!(root, %{
      ".gatehouse.exs" => "[generated: [{#{inspect(@lock)}, #{inspect(@writer)}}]]\n",
      @lock => @written,
      "lib/app.ex" => "defmodule App do\nend\n"
    })

    %{root: root}
  end

  @tag subject: "testing/FR-1007/S1"
  test "a hand-edited prebuilt lock fails naming the lock and its writer", %{root: root} do
    File.write!(Path.join(root, @lock), String.replace(@written, "3.14.3", "3.14.4"))

    assert {:ok, [finding]} = Generated.findings(root, touched: MapSet.new([@lock]))
    assert finding =~ @lock and finding =~ @writer
    assert {:error, message} = Generated.main(root, touched: MapSet.new([@lock]))
    assert message =~ @writer
    assert File.read!(Path.join(root, @lock)) =~ "3.14.4"
  end

  @tag subject: "testing/FR-1007/S2"
  test "a file its writer wrote passes", %{root: root} do
    assert {:ok, []} = Generated.findings(root, touched: MapSet.new([@lock]))
  end

  @tag subject: "testing/FR-1007/S3"
  test "a diff that touches no registered file runs no writer", %{root: root} do
    File.write!(Path.join(root, @lock), "edited by hand\n")
    File.rm!(Path.join(System.get_env("PATH") |> String.split(":") |> hd(), "mix"))

    assert {:none, []} = Generated.findings(root, touched: MapSet.new(["lib/app.ex"]))
  end
end
