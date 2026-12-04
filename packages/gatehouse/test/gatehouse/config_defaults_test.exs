defmodule Gatehouse.ConfigDefaultsTest do
  # guards: Gatehouse.Config
  use ExUnit.Case, async: true

  alias Gatehouse.Config
  alias Mix.Tasks.Gatehouse.Config, as: Task

  defmodule Owner do
    @behaviour Gatehouse.Config.Section
    def defaults,
      do: [source_rules: [owner: [module: Gatehouse.ConfigDefaultsTest.M, file: "f.ex"]]]
  end

  defmodule Upstream do
    @behaviour Gatehouse.Config.Section
    def defaults, do: [openspec: [upstream: ["one"]]]
  end

  defmodule OtherUpstream do
    @behaviour Gatehouse.Config.Section
    def defaults, do: [openspec: [upstream: ["two"]]]
  end

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp write(dir, text), do: File.write!(Path.join(dir, ".gatehouse.exs"), text)

  @tag scenario: "gates/FR-067/S1"
  test "a nested key keeps the default row", %{tmp_dir: dir} do
    write(dir, "[extensions: [#{inspect(Owner)}], source_rules: [owner: [key: :k]]]")

    assert Config.section(:source_rules, dir)[:owner] ==
             [module: Gatehouse.ConfigDefaultsTest.M, file: "f.ex", key: :k]
  end

  test "a value the file writes that is not a keyword replaces the default whole", %{
    tmp_dir: dir
  } do
    write(dir, "[extensions: [#{inspect(Owner)}], source_rules: [owner: :off]]")
    assert Config.section(:source_rules, dir)[:owner] == :off
  end

  test "an extension that is not loaded supplies nothing", %{tmp_dir: dir} do
    write(dir, "[extensions: [Not.Loaded.Here], base: \"main\"]")
    assert Config.read(dir) == [extensions: [Not.Loaded.Here], base: "main"]
  end

  @tag scenario: "gates/FR-067/S2"
  test "two defaults for one key fail naming both modules and the key path", %{tmp_dir: dir} do
    write(dir, "[extensions: [#{inspect(Upstream)}, #{inspect(OtherUpstream)}]]")

    error = assert_raise ArgumentError, fn -> Config.read(dir) end
    assert error.message =~ inspect(Upstream)
    assert error.message =~ inspect(OtherUpstream)
    assert error.message =~ "openspec.upstream"
  end

  @tag scenario: "gates/FR-067/S3"
  test "the source of a defaulted value is explained", %{tmp_dir: dir} do
    write(dir, "[extensions: [#{inspect(Owner)}], source_rules: [owner: [key: :k]]]")
    Config.put_scoped(:root, dir)

    Task.run(["source_rules.owner.module", "--explain"])
    assert_received {:mix_shell, :info, [line]}
    assert line =~ inspect(Gatehouse.ConfigDefaultsTest.M)
    assert line =~ "extension #{inspect(Owner)}"

    assert Config.explain([:source_rules, :owner, :key], dir) == {:ok, :k, "file"}
  end
end
