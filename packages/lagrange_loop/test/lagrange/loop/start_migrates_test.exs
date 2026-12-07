defmodule Lagrange.Loop.StartMigratesTest do
  # protects: coding-loop/FR-2059 a watch or run start on a loop database
  # missing only pending loop migrations applies them as setup does and goes
  # on; when applying fails it refuses naming the migration; setup's unit
  # stays setup's.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the commands change the process cwd, and migrating takes the schema_migrations lock"

  alias Lagrange.Loop.Repo

  @moduletag :real_schemas

  @latest 20_261_205_145_236
  @latest_name "20261205145236_keep_an_inbox_cursor_per_client"

  defp forget!(version) do
    on_exit(fn ->
      Repo.query!(
        "INSERT INTO schema_migrations (version, inserted_at) VALUES ($1, now()) ON CONFLICT DO NOTHING",
        [version]
      )
    end)

    Repo.query!("DELETE FROM schema_migrations WHERE version = $1", [version])
  end

  defp applied?(version),
    do:
      Repo.query!("SELECT count(*) FROM schema_migrations WHERE version = $1", [version]).rows ==
        [[1]]

  defp loop!(root, args) do
    LagrangeTestKit.Shell.capture()
    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.command(args, []) end)
  end

  @tag scenario: "coding-loop/FR-2059/S1"
  test "a watch start applies the pending loop migration and ticks", %{dir: dir} do
    root = repo!(dir, %{})
    forget!(@latest)
    Repo.query!("DROP TABLE inbox_cursors")

    loop!(root, ["watch", "--once"])

    assert applied?(@latest)
    assert_received {:mix_shell, :info, ["the loop database lacks the migration " <> name]}
    assert name =~ @latest_name
    refute_received {:mix_shell, :info, ["the loop's database is ready"]}
  end

  @tag scenario: "coding-loop/FR-2059/S2"
  test "a start whose migration fails to apply refuses naming it", %{dir: dir} do
    root = repo!(dir, %{})
    forget!(@latest)

    error = assert_raise Mix.Error, fn -> loop!(root, ["watch", "--once"]) end

    assert error.message =~ "lacks the migration #{@latest_name} and applying it failed"
    assert error.message =~ "inbox_cursors"
    assert error.message =~ "run mix lagrange.loop setup"
    refute applied?(@latest)
  end
end
