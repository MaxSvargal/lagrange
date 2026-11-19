defmodule Gatehouse.RunEnvTest do
  @moduledoc """
  `testing/FR-1387`: a `gate_run` event holds `env`, a hash over the
  toolchain versions, the dependency lock files and the image digest.
  """
  # protects: testing/FR-1387, the environment fingerprint of a gate run
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.{Catches, Gates, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @first %{"elixir" => "1.20.4", "otp" => "28.1", "node" => "v22.1.0"}

  setup %{tmp_dir: dir} do
    repo!(dir, %{"a.txt" => "a", "mix.lock" => "%{}\n"})
    %{root: dir}
  end

  @tag subject: "testing/FR-1387/S1"
  test "a changed toolchain changes the fingerprint", %{root: root} do
    run(root, @first)
    run(root, %{@first | "otp" => "28.2"})
    run(root, @first)

    assert [first, second, third] = envs(root)
    assert is_binary(first)
    assert first != second
    assert third == first
  end

  @tag subject: "testing/FR-1387/S1"
  test "a lock file enters the fingerprint and other files do not", %{root: root} do
    run(root, @first)
    File.write!(Path.join(root, "a.txt"), "b")
    run(root, @first)
    commit!(root, "mix.lock", "%{a: 1}\n")
    run(root, @first)

    assert [first, same, locked] = envs(root)
    assert same == first
    assert locked != first
  end

  defp run(root, toolchain) do
    results = Gates.run([%Step{name: "compile", run: fn _ -> :ok end, fix: {:edit, "x"}}])
    Catches.record(root, "precommit", results, env: %{}, toolchain: toolchain)
  end

  defp commit!(root, file, text) do
    File.write!(Path.join(root, file), text)
    {_, 0} = System.cmd("git", ["add", file], cd: root)

    {_, 0} =
      System.cmd("git", ~w(-c user.email=t@t -c user.name=t commit -q -m lock), cd: root)
  end

  defp envs(root) do
    root
    |> Gatehouse.Events.path()
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&JSON.decode!/1)
    |> Enum.filter(&(&1["kind"] == "gate_run"))
    |> Enum.map(& &1["data"]["env"])
  end
end
