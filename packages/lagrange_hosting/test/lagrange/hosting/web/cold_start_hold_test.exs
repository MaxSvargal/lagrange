defmodule Lagrange.Hosting.Web.ColdStartHoldTest do
  @moduledoc """
  A request that wakes a site is held briefly before it is told the site is
  starting, and the number held at once is bounded (`sandbox/FR-332`).
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]
  import Plug.Test, only: [conn: 2]

  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.Routing.DomainRegistration
  alias Lagrange.Hosting.Routing.PageSnapshot
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Hosting.Web.ColdStart
  alias Lagrange.Platform.TestSupport.Generators.Tenancy

  @endpoint Lagrange.Hosting.Test.Endpoint

  setup do
    ctx = %{
      stack: Mechanism.install(:healthy, stack: :recording),
      tenant: Tenancy.active_tenant()
    }

    Map.merge(ctx, sleeping(ctx))
  end

  defp request(conn) do
    conn = Plug.Conn.put_req_header(conn, "accept", "text/html")
    @endpoint.call(conn, @endpoint.init([]))
  end

  defp timed(fun) do
    started = System.monotonic_time(:millisecond)
    result = fun.()
    {result, System.monotonic_time(:millisecond) - started}
  end

  @tag scenario: "sandbox/FR-332/S1"
  test "a fast wake looks like a slow page, not an error", ctx do
    with_config(:lagrange_hosting, [{ColdStart, hold_ms: 8_000}])

    Task.start_link(fn ->
      Process.sleep(3_000)
      Mechanism.set_status(ctx.record, :running)
    end)

    {conn, elapsed} = timed(fn -> request(conn(:get, "http://#{ctx.hostname}/menu?day=1")) end)

    assert conn.status == 307
    assert ["/menu?day=1"] = Plug.Conn.get_resp_header(conn, "location")
    assert elapsed in 2_500..6_000
  end

  @tag scenario: "sandbox/FR-332/S2"
  test "a slow wake falls back to the snapshot or the page", ctx do
    with_config(:lagrange_hosting, [{ColdStart, hold_ms: 500}])

    {waiting, elapsed} = timed(fn -> request(conn(:get, "http://#{ctx.hostname}/menu")) end)

    assert waiting.status == 503
    assert waiting.resp_body =~ "<h1>Waking up</h1>"
    assert elapsed >= 500

    snapshot = request(conn(:get, "http://#{ctx.hostname}/"))
    assert snapshot.status == 200
    assert snapshot.resp_body =~ "Fresh bread"
  end

  @tag scenario: "sandbox/FR-332/S3"
  test "the hold is bounded", ctx do
    with_config(:lagrange_hosting, [{ColdStart, hold_ms: 3_000}])

    held =
      for _ <- 1..ColdStart.hold_bound() do
        Task.async(fn -> request(conn(:get, "http://#{ctx.hostname}/menu")) end)
      end

    await_held(ctx.environment.id, ColdStart.hold_bound())

    {over, elapsed} = timed(fn -> request(conn(:get, "http://#{ctx.hostname}/menu")) end)

    assert over.status == 503
    assert elapsed < 3_000
    assert Enum.all?(Task.await_many(held, 10_000), &(&1.status == 503))
  end

  defp await_held(environment_id, count, tries \\ 500) do
    cond do
      Registry.count_match(ColdStart.Holds, environment_id, :_) >= count ->
        :ok

      tries == 0 ->
        flunk("#{count} requests were never held at once")

      true ->
        Process.sleep(10)
        await_held(environment_id, count, tries - 1)
    end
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
    hostname = "hold-#{System.unique_integer([:positive])}-#{suffix}.example.com"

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
        %{path: "/", content_type: "text/html", body: "<h1>Fresh bread</h1>"}
      ])

    %{hostname: hostname, environment: environment, record: record}
  end
end
