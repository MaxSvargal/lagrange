defmodule LagrangeApp.ReleasePendingTest do
  @moduledoc "The pending-migrations count reads `schema_migrations` and never writes (`deployment/FR-391`)."
  # protects: LagrangeApp.Release.pending_migrations/1
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias LagrangeApp.Release
  alias LagrangeApp.ReleaseFixture, as: Fixture
  alias LagrangeApp.ReleaseFixture.Repo

  # A per-run leaf, so two runs of this suite keep their migration files apart.
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup_all do
    %{server: Fixture.server!()}
  end

  setup %{server: server, tmp_dir: dir} do
    url = Fixture.database!(server)

    for file <- [
          "20261101000000_first.exs",
          "20261102000000_second.exs",
          "helper.exs",
          "notes.md"
        ],
        do: File.write!(Path.join(dir, file), "")

    with_config(:lagrange_app, [{Release, migration_paths: [dir]}])
    %{url: url}
  end

  defp applied!(url, versions) do
    Fixture.query!(
      url,
      "CREATE TABLE schema_migrations (version bigint PRIMARY KEY, inserted_at timestamp(0))"
    )

    for version <- versions,
        do: Fixture.query!(url, "INSERT INTO schema_migrations VALUES ($1, now())", [version])
  end

  defp tables(url) do
    %{rows: [[count]]} =
      Fixture.query!(url, "SELECT count(*) FROM pg_tables WHERE schemaname = 'public'")

    count
  end

  @tag scenario: "deployment/FR-391/S1"
  test "a role with no create right counts the unapplied file and creates nothing", %{url: url} do
    applied!(url, [20_261_101_000_000])
    reader = Fixture.reader!(url, ["schema_migrations"])
    Fixture.repo!(reader)

    assert Release.pending_migrations(Repo) == [20_261_102_000_000]
    assert Fixture.owned(reader) == 0
    assert tables(url) == 1
  end

  @tag scenario: "deployment/FR-391/S2"
  test "every file applied is no pending version", %{url: url} do
    applied!(url, [20_261_101_000_000, 20_261_102_000_000])
    Fixture.repo!(url)

    assert Release.pending_migrations(Repo) == []
  end

  @tag scenario: "deployment/FR-391/S3"
  test "with no version table every version is pending and no table is created", %{url: url} do
    Fixture.repo!(url)

    assert Release.pending_migrations(Repo) == [20_261_101_000_000, 20_261_102_000_000]
    assert tables(url) == 0
  end

  test "a version listed twice across paths counts once", %{url: url, tmp_dir: dir} do
    other = Path.join(dir, "other")
    File.mkdir_p!(other)
    File.write!(Path.join(other, "20261102000000_second.exs"), "")
    with_config(:lagrange_app, [{Release, migration_paths: [dir, other]}])
    Fixture.repo!(url)

    assert Release.pending_migrations(Repo) == [20_261_101_000_000, 20_261_102_000_000]
  end
end
