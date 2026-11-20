defmodule Lagrange.Hosting.Web.ColdStartSnapshotTest do
  @moduledoc """
  A cookie-less visitor of a sleeping site gets its snapshot at once while it
  wakes; every other request keeps the waiting page (`sandbox/FR-331`).
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  @moduletag :capture_log

  import Plug.Test, only: [conn: 2]

  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.Routing.DomainRegistration
  alias Lagrange.Hosting.Routing.PageSnapshot
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Hosting.Workers.ColdStartWorker
  alias Lagrange.Platform.TestSupport.Generators.Tenancy

  @endpoint Lagrange.Hosting.Test.Endpoint

  @home "<html><head><title>Bakery</title></head><body><h1>Fresh bread</h1></body></html>"

  setup do
    ctx = %{
      stack: Mechanism.install(:healthy, stack: :recording),
      tenant: Tenancy.active_tenant()
    }

    Map.merge(ctx, sleeping(ctx))
  end

  defp request(conn), do: @endpoint.call(conn, @endpoint.init([]))

  @tag scenario: "sandbox/FR-331/S1"
  test "the home page comes back from the snapshot", %{hostname: hostname} = ctx do
    conn = request(conn(:get, "http://#{hostname}/"))

    assert conn.halted
    assert conn.status == 200
    assert ["no-store"] = Plug.Conn.get_resp_header(conn, "cache-control")
    assert [captured_at] = Plug.Conn.get_resp_header(conn, "x-lagrange-snapshot")
    assert {:ok, _at, 0} = DateTime.from_iso8601(captured_at)
    assert ["text/html; charset=utf-8"] = Plug.Conn.get_resp_header(conn, "content-type")
    assert conn.resp_body =~ "<h1>Fresh bread</h1>"
    assert conn.resp_body =~ "Saved copy"
    assert conn.resp_body =~ "x-lagrange-snapshot-probe"

    css = request(conn(:get, "http://#{hostname}/assets/app.css"))
    assert css.status == 200
    assert css.resp_body == "body{color:red}"

    assert [job] = all_enqueued(worker: ColdStartWorker)
    assert job.args["environment_id"] == ctx.environment.id
  end

  @tag scenario: "sandbox/FR-331/S2"
  test "a path the snapshot lacks, or a visitor with a cookie, gets the waiting page", ctx do
    missing = request(conn(:get, "http://#{ctx.hostname}/menu"))

    with_cookie =
      conn(:get, "http://#{ctx.hostname}/")
      |> Plug.Conn.put_req_header("cookie", "_session=abc")
      |> request()

    with_credentials =
      conn(:get, "http://#{ctx.hostname}/")
      |> Plug.Conn.put_req_header("authorization", "Basic YTpi")
      |> request()

    posted = request(conn(:post, "http://#{ctx.hostname}/"))

    for conn <- [missing, with_cookie, with_credentials, posted] do
      assert conn.status == 503
      assert ["5"] = Plug.Conn.get_resp_header(conn, "retry-after")
      assert conn.resp_body =~ "<h1>Waking up</h1>"
      refute conn.resp_body =~ "Fresh bread"
    end
  end

  @tag scenario: "sandbox/FR-331/S2"
  test "the snapshot page's own probe is told the site still sleeps", ctx do
    conn =
      conn(:head, "http://#{ctx.hostname}/")
      |> Plug.Conn.put_req_header("x-lagrange-snapshot-probe", "1")
      |> request()

    assert conn.status == 503
  end

  defp sleeping(%{stack: stack, tenant: tenant}) do
    project =
      Ash.create!(Project, %{owner_ref: tenant.id, name: "sleepy"},
        action: :create,
        authorize?: false
      )

    environment =
      Ash.create!(
        Environment,
        %{
          project_id: project.id,
          name: "env-#{System.unique_integer([:positive])}",
          target_stack: :elixir,
          template_name: "elixir",
          idle_timeout_seconds: 300,
          network_allowlist: nil
        },
        action: :create,
        authorize?: false
      )

    suffix = 8 |> :crypto.strong_rand_bytes() |> Base.encode16(case: :lower)
    hostname = "snap-#{System.unique_integer([:positive])}-#{suffix}.example.com"

    Ash.create!(
      DomainRegistration,
      %{hostname: hostname, kind: :derived, environment_id: environment.id, tenant_id: tenant.id},
      action: :attach,
      authorize?: false
    )

    record =
      Ash.create!(
        SandboxRecord,
        %{
          id: Ash.UUID.generate(),
          owner_ref: tenant.id,
          template_ref: environment.template_name,
          environment_ref: to_string(environment.id),
          mechanism: stack
        },
        action: :provision,
        authorize?: false
      )

    Mechanism.set_status(record, :stopped)

    :ok =
      PageSnapshot.replace(environment.id, tenant.id, [
        %{path: "/", content_type: "text/html; charset=utf-8", body: @home},
        %{path: "/assets/app.css", content_type: "text/css", body: "body{color:red}"}
      ])

    %{hostname: hostname, environment: environment, record: record}
  end
end
