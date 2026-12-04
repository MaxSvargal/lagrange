defmodule Lagrange.Loop.SchemaCheckTest do
  # protects: coding-loop/FR-512 a loop command on a database missing a
  # migration names it and `run mix lagrange.loop setup`, changes nothing
  # and exits non-zero; setup is exempt; an MCP tool answers the same.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the commands change the process cwd, and setup takes the schema_migrations lock"

  alias Lagrange.Loop.{Mcp, Repo}

  @target 20_261_113_220_920
  @target_name "20261113220920_decide_items_once"
  @latest 20_261_125_223_017

  defp forget!(version),
    do: Repo.query!("DELETE FROM schema_migrations WHERE version = $1", [version])

  defp items, do: Repo.query!("SELECT count(*) FROM items").rows

  defp loop!(root, args) do
    LagrangeTestKit.Shell.capture()
    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.command(args, []) end)
  end

  @tag scenario: "coding-loop/FR-512/S1"
  test "approve on a database missing a migration names it and changes nothing", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: "## 1. One\n\n- [ ] 1.1 One\n"}})
    forget!(@target)
    before = items()

    error = assert_raise Mix.Error, fn -> loop!(root, ["approve", "c"]) end

    assert error.message =~ "run mix lagrange.loop setup"
    assert error.message =~ @target_name
    refute error.message =~ "Postgrex"
    assert items() == before
  end

  @tag scenario: "coding-loop/FR-512/S2"
  @tag :real_schemas
  test "setup on the same database migrates it", %{dir: dir} do
    root = repo!(dir, %{})
    forget!(@latest)
    Repo.query!("ALTER TABLE loops DROP COLUMN code, DROP COLUMN config, DROP COLUMN lock")

    loop!(root, ["setup"])

    assert_received {:mix_shell, :info, ["the loop's database is ready"]}

    assert [[1]] =
             Repo.query!("SELECT count(*) FROM schema_migrations WHERE version = $1", [@latest]).rows
  end

  @tag scenario: "coding-loop/FR-512/S3"
  test "the approve tool answers with the same error", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: "## 1. One\n\n- [ ] 1.1 One\n"}})
    forget!(@target)

    request =
      JSON.encode!(%{
        "jsonrpc" => "2.0",
        "id" => 1,
        "method" => "tools/call",
        "params" => %{"name" => "approve", "arguments" => %{"args" => ["c"]}}
      })

    %{"result" => result} = File.cd!(root, fn -> Mcp.handle(request) end)

    assert result["isError"] == true
    assert Enum.map_join(result["content"], "", & &1["text"]) =~ "run mix lagrange.loop setup"
  end
end
