# protects: coding-loop/FR-666 the watch and status parse each change's contract once, and not again in the next process while it is unchanged
defmodule Lagrange.Loop.WatchReadParseOnceTest do
  @moduledoc """
  On dev1 `mix lagrange.loop status` in RESHER (176 changes, 3.9 MB of
  `contract.yaml`, 482 dependency edges) ran past five minutes, every sample
  of its stack inside the YAML parser under `Gatehouse.OpenSpec.Contract.parse/1`,
  called from `Lagrange.Loop.Watch.apps/1` and
  `Gatehouse.OpenSpec.DependencyMet.anchors/3`. This counts the YAML parses of
  contract text during one `Lagrange.Loop.Watch.read/2`.
  """
  use ExUnit.Case, async: true

  import Lagrange.Loop.Case, only: [repo!: 2, planned: 2, contract_of: 2]

  alias Lagrange.Loop.Watch

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @marker "ParseOnceMarker"

  setup %{tmp_dir: dir} do
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_LOOP_HOST" => Path.join(dir, "no_loop_host.exs")})
    Gatehouse.Config.put_scoped(:env, %{"GATEHOUSE_YAML_CACHE" => Path.join(dir, "yaml-cache")})

    :ok
  end

  # The YAML parses of text holding the marker, that is of this fixture's contracts.
  defp parses(fun) do
    Code.ensure_loaded!(YamlElixir)
    :erlang.trace_pattern({YamlElixir, :read_from_string, :_}, true, [:global])

    # Only the reading process and those it spawns are traced, so a parse
    # in another test counts nowhere; the read runs in its own process, as
    # each `mix lagrange.loop` run is one.
    parent = self()
    ref = make_ref()

    reader =
      spawn(fn ->
        # The test's scoped settings reach the reader as they reach a task.
        Process.put(:"$callers", [parent])

        receive do
          :go -> send(parent, {ref, fun.()})
        end
      end)

    :erlang.trace(reader, true, [:call, :set_on_spawn, {:tracer, self()}])

    try do
      send(reader, :go)

      receive do
        {^ref, _result} -> :ok
      end
    after
      :erlang.trace_pattern({YamlElixir, :read_from_string, :_}, false, [:global])
    end

    collect(0)
  end

  defp collect(n) do
    receive do
      {:trace, _pid, :call, {YamlElixir, :read_from_string, [text | _]}} ->
        collect(if(is_binary(text) and text =~ @marker, do: n + 1, else: n))
    after
      200 -> n
    end
  end

  defp contract(name), do: contract_of([{"#{@marker}.#{name}", "read"}], ["app_#{name}"])

  # Four changes, three of them depending on `a`.
  defp tree(dir) do
    changes =
      for name <- ~w(a b c d), into: %{} do
        meta =
          if name == "a", do: "status: approved\n", else: "status: approved\ndepends_on: [a]\n"

        {name, planned(meta, %{contract: contract(name)})}
      end

    root = repo!(dir, changes)
    {root, Gatehouse.OpenSpec.settings(root)}
  end

  defp read(root, settings), do: fn -> assert length(Watch.read(root, settings)) == 4 end

  @tag scenario: "coding-loop/FR-666/S1"
  test "four contracts and three edges onto one change parse four times", %{tmp_dir: dir} do
    {root, settings} = tree(dir)
    assert parses(read(root, settings)) <= 4
  end

  @tag scenario: "coding-loop/FR-666/S2"
  test "the next process parses only the contract that changed", %{tmp_dir: dir} do
    {root, settings} = tree(dir)
    assert parses(read(root, settings)) == 4
    assert parses(read(root, settings)) == 0

    File.write!(Path.join([root, "openspec", "changes", "b", "contract.yaml"]), contract("b2"))
    assert parses(read(root, settings)) == 1
  end

  @tag scenario: "coding-loop/FR-666/S2"
  test "a kept contract that does not read back is parsed again", %{tmp_dir: dir} do
    {root, settings} = tree(dir)
    assert parses(read(root, settings)) == 4

    for path <- Path.wildcard(Path.join([dir, "yaml-cache", "*.json"])),
        do: File.write!(path, "not json")

    assert parses(read(root, settings)) == 4
  end
end
