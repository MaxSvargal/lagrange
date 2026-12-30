defmodule LagrangeApp.HealthTest do
  @moduledoc "The health contract answers 200 only on a database that is ready (`deployment/FR-392`)."
  # protects: LagrangeApp.Health.check/1 and LagrangeApp.Health.Plug
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias LagrangeApp.Health
  alias LagrangeApp.ReleaseFixture, as: Fixture
  alias LagrangeApp.ReleaseFixture.Repo

  # A per-run leaf, so two runs of this suite keep their migration files apart.
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @versions [20_261_101_000_000, 20_261_102_000_000]

  setup_all do
    %{server: Fixture.server!()}
  end

  setup %{server: server, tmp_dir: dir} do
    url = Fixture.database!(server)
    for version <- @versions, do: File.write!(Path.join(dir, "#{version}_step.exs"), "")
    with_config(:lagrange_app, [{LagrangeApp.Release, migration_paths: [dir]}])
    %{url: url}
  end

  defp migrated!(url) do
    Fixture.query!(
      url,
      "CREATE TABLE schema_migrations (version bigint PRIMARY KEY, inserted_at timestamp(0))"
    )

    for version <- @versions,
        do: Fixture.query!(url, "INSERT INTO schema_migrations VALUES ($1, now())", [version])
  end

  defp request(opts) do
    Plug.Test.conn(:get, "/healthz") |> Health.Plug.call(Health.Plug.init(opts))
  end

  @tag scenario: "deployment/FR-392/S1"
  test "a migrated database is 200", %{url: url} do
    migrated!(url)
    Fixture.repo!(url)

    assert Health.check(Repo) == {200, %{status: "ok"}}
  end

  @tag scenario: "deployment/FR-392/S2"
  test "an empty database is 503 with the number of pending versions", %{url: url} do
    Fixture.repo!(url)

    assert Health.check(Repo) ==
             {503, %{status: "error", reason: "migrations_pending", pending: 2}}
  end

  @tag scenario: "deployment/FR-392/S3"
  test "a repo whose connection is refused makes the plug answer 503", %{url: url} do
    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(socket)
    :ok = :gen_tcp.close(socket)

    refused =
      url
      |> URI.parse()
      |> Map.merge(%{host: "127.0.0.1", port: port, query: nil})
      |> URI.to_string()

    capture_log(fn ->
      Fixture.repo!(refused, queue_target: 20, queue_interval: 40, backoff_min: 10)
      conn = request(repo: Repo, version: "1.2.3", header: "x-product-version")

      assert conn.status == 503
      assert conn.halted

      assert Jason.decode!(conn.resp_body) == %{
               "status" => "error",
               "reason" => "database_unreachable"
             }

      assert Plug.Conn.get_resp_header(conn, "x-product-version") == ["1.2.3"]
      assert ["application/json" <> _charset] = Plug.Conn.get_resp_header(conn, "content-type")
    end)
  end

  @tag scenario: "deployment/FR-392/S4"
  test "a repo that answers a query but cannot read its versions is 503, not a crash", %{
    url: url
  } do
    migrated!(url)
    Fixture.repo!(Fixture.reader!(url))

    assert Health.check(Repo) ==
             {503, %{status: "error", reason: "migrations_unknown"}}
  end

  test "a repo that is not started is unreachable" do
    assert Health.check(Repo) ==
             {503, %{status: "error", reason: "database_unreachable"}}
  end

  test "the plug answers 200 on a ready database with the version from a function", %{url: url} do
    migrated!(url)
    Fixture.repo!(url)
    conn = request(repo: Repo, version: {Enum, :join, [["1", "2", "3"], "."]})

    assert conn.status == 200
    assert Jason.decode!(conn.resp_body) == %{"status" => "ok"}
    assert Plug.Conn.get_resp_header(conn, "x-app-version") == ["1.2.3"]
  end
end
