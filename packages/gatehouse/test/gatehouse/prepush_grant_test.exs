defmodule Gatehouse.PrepushGrantTest do
  # protects: gates/FR-1580, an agent's prepush or full suite is refused with
  # exit 77 unless the runner or the orchestrator granted it; deployment/FR-2023,
  # the remote client passes the grant to the lane gate
  # guards: Gatehouse.PrepushGrant
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, Gates, PrepushGrant}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Gate do
    @moduledoc false
    def steps(_gate) do
      [
        %Gatehouse.Step{
          name: "marker",
          run: fn _ ->
            File.write!(Path.join(Gatehouse.Config.root(), "marker"), "")
            :ok
          end,
          fix: {:edit, "x"}
        }
      ]
    end
  end

  defmodule Table do
    @moduledoc false
    def base_lanes, do: [{"test", "", [], []}]
    def split(_name), do: :single
    def named_lanes(_name, _args), do: []
  end

  setup %{tmp_dir: dir} do
    Config.put_scoped(:root, dir)
    :ok
  end

  defp as(env), do: Config.put_scoped(:env, Map.merge(%{"GATEHOUSE_PREPUSH_BY" => nil}, env))

  defp refused(fun) do
    assert catch_exit(fun.()) == {:shutdown, 77}
    assert_received {:mix_shell, :error, [text]}
    text
  end

  @tag scenario: "gates/FR-1580/S1"
  test "a lane's prepush exits 77 naming what to run instead and runs no step", %{tmp_dir: dir} do
    as(%{"GATEHOUSE_ACTOR" => "agent", "GATEHOUSE_LOOP" => "1"})

    text = refused(fn -> Gates.main(:prepush, [gates: Gate], []) end)

    assert text =~ "mix precommit"
    assert text =~ "prepush=skipped"
    assert text =~ "the train runs the one prepush"
    refute File.exists?(Path.join(dir, "marker"))
  end

  @tag scenario: "gates/FR-1580/S2"
  test "the train's and the verdict's grant let an agent's prepush through" do
    for by <- ~w(loop-train loop-verdict orchestrator) do
      as(%{"GATEHOUSE_ACTOR" => "agent", "GATEHOUSE_PREPUSH_BY" => by})
      assert PrepushGrant.refuse!("mix prepush") == :ok
      assert PrepushGrant.holder() == by
    end

    as(%{"GATEHOUSE_ACTOR" => "agent", "GATEHOUSE_PREPUSH_BY" => "lane"})
    refused(fn -> PrepushGrant.refuse!("mix prepush") end)
  end

  @tag scenario: "gates/FR-1580/S3"
  test "an agent's full suite is refused, its named lanes are not", %{tmp_dir: dir} do
    as(%{"GATEHOUSE_ACTOR" => "agent", "GATEHOUSE_LOOP" => "1"})

    refused(fn -> Gatehouse.Tests.Lanes.main([], root: dir, table: Table) end)
    refused(fn -> Gatehouse.Tests.Lanes.main(["--full"], root: dir, table: Table) end)
    refused(fn -> PrepushGrant.refuse_command!(~w(mix test.lanes)) end)

    Gatehouse.Tests.Lanes.main(["--set", "contracts"], root: dir, table: Table)
    assert_received {:mix_shell, :info, ["lanes: none to run"]}
    assert PrepushGrant.refuse_command!(~w(mix gatehouse.lanes --set contracts)) == :ok
    assert PrepushGrant.refuse_command!(~w(mix precommit)) == :ok
  end

  @tag scenario: "gates/FR-1580/S4"
  test "a person or the orchestrator needs no grant" do
    for actor <- [nil, "orchestrator", "runner"] do
      as(%{"GATEHOUSE_ACTOR" => actor})
      assert PrepushGrant.refuse!("mix prepush") == :ok
    end
  end

  @tag scenario: "deployment/FR-2023/S4"
  test "the lane gate's grant argument is the caller's holder, none for an agent without one" do
    as(%{"GATEHOUSE_ACTOR" => "agent", "GATEHOUSE_PREPUSH_BY" => "loop-train"})
    assert PrepushGrant.args() == ["--grant=loop-train"]

    as(%{"GATEHOUSE_ACTOR" => nil})
    assert PrepushGrant.args() == ["--grant=person"]

    as(%{"GATEHOUSE_ACTOR" => "agent"})
    assert PrepushGrant.args() == []
  end
end
