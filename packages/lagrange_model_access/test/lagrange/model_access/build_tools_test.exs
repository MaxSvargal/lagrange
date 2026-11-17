defmodule Lagrange.ModelAccess.BuildToolsTest do
  @moduledoc "The catalog names the harness's sub-agent tool, and a launch passes it (`agents/FR-550`)."
  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.Catalog
  alias Lagrange.ModelAccess.Cli.Args

  @tag scenario: "agents/FR-550/S2"
  test "the catalog holds Agent beside Task, and a launch naming it passes it in --tools" do
    assert "Agent" in Catalog.builtin_tools()
    assert "Task" in Catalog.builtin_tools()

    args = Args.pinned_config_args(tools: ["Read", "Agent"])
    [list] = args |> Enum.drop_while(&(&1 != "--tools")) |> Enum.drop(1) |> Enum.take(1)
    assert list == "Read,Agent"
  end
end
