defmodule Lagrange.Hosting.Web.ColdStartTest do
  @moduledoc """
  A product endpoint that calls the extensions' plug mount answers a stopped
  tenant application's host name with hosting's cold-start plug
  (`web-shell/FR-433`).
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  @moduletag :capture_log

  import Plug.Test, only: [conn: 2, conn: 3]

  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.Routing.DomainRegistration
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Hosting.Workers.ColdStartWorker
  alias Lagrange.Platform.TestSupport.Generators.Tenancy

  @endpoint Lagrange.Hosting.Test.Endpoint

  setup do
    %{stack: Mechanism.install(:healthy, stack: :recording), tenant: Tenancy.active_tenant()}
  end

  defp request(conn), do: @endpoint.call(conn, @endpoint.init([]))

  @tag scenario: "web-shell/FR-433/S1"
  @tag subject: "web-shell/FR-433/S1/a-stopped-host-is-told-to-wait-and-one"
  test "a stopped host is told to wait, and one start is enqueued", ctx do
    %{hostname: hostname, environment: environment} = stopped(ctx)

    responses = for _ <- 1..3, do: request(conn(:get, "http://#{hostname}/"))

    for conn <- responses do
      assert conn.halted
      assert conn.status == 503
      assert ["5"] = Plug.Conn.get_resp_header(conn, "retry-after")
      assert conn.resp_body =~ ~s|http-equiv="refresh"|
      assert conn.resp_body =~ "<h1>Waking up</h1>"
      refute conn.resp_body =~ hostname
    end

    assert [job] = all_enqueued(worker: ColdStartWorker)
    assert job.args["environment_id"] == environment.id
  end

  @tag scenario: "web-shell/FR-433/S1"
  @tag subject: "web-shell/FR-433/S1/the-body-of-a-stopped-host-s-request-is"
  test "the body of a stopped host's request is never read", ctx do
    %{hostname: hostname} = stopped(ctx)

    conn =
      conn(:post, "http://#{hostname}/submit", "secret=value")
      |> Plug.Conn.put_req_header("content-type", "application/x-www-form-urlencoded")
      |> request()

    assert conn.status == 503
    assert %Plug.Conn.Unfetched{} = conn.body_params
  end

  @tag scenario: "web-shell/FR-433/S1"
  @tag subject: "web-shell/FR-433/S1/a-starting-sandbox-gets-no-second-start"
  test "a starting sandbox gets no second start", ctx do
    %{hostname: hostname, record: record} = stopped(ctx)
    Mechanism.set_status(record, :starting)

    assert request(conn(:get, "http://#{hostname}/")).status == 503
    assert all_enqueued(worker: ColdStartWorker) == []
  end

  @tag scenario: "web-shell/FR-433/S1"
  @tag subject: "web-shell/FR-433/S1/the-platform-s-own-and-unknown-hosts"
  test "the platform's own and unknown hosts reach the router" do
    for url <- ["/nowhere", "http://nobody-owns-this.example.com/nowhere"] do
      assert request(conn(:get, url)).status == 404
    end

    assert all_enqueued(worker: ColdStartWorker) == []
  end

  @tag scenario: "web-shell/FR-1949/S1"
  @tag subject: "web-shell/FR-1949/S1/a-russian-browser-gets-the-russian"
  test "a Russian browser gets the Russian starting screen", ctx do
    %{hostname: hostname} = stopped(ctx)

    conn =
      conn(:get, "http://#{hostname}/")
      |> Plug.Conn.put_req_header("accept-language", "ru-RU,ru;q=0.9,en;q=0.8")
      |> request()

    assert conn.status == 503
    assert conn.resp_body =~ ~s(<html lang="ru">)

    for msgid <- ["Starting…", "Waking up"] do
      translated = russian(msgid)
      refute translated == msgid
      assert conn.resp_body =~ translated
    end

    assert ["accept-language"] = Plug.Conn.get_resp_header(conn, "vary")
  end

  @tag scenario: "web-shell/FR-1949/S2"
  @tag subject: "web-shell/FR-1949/S2/an-unsupported-or-missing-language"
  test "an unsupported or missing language gets the English screen", ctx do
    %{hostname: hostname} = stopped(ctx)

    for header <- [["de"], []] do
      conn =
        Enum.reduce(header, conn(:get, "http://#{hostname}/"), fn value, conn ->
          Plug.Conn.put_req_header(conn, "accept-language", value)
        end)
        |> request()

      assert conn.resp_body =~ ~s(<html lang="en">)
      assert conn.resp_body =~ "<title>Starting…</title>"
      assert conn.resp_body =~ "<h1>Waking up</h1>"
    end
  end

  defp russian(msgid) do
    Gettext.with_locale(Lagrange.Hosting.Gettext, "ru", fn ->
      Gettext.dgettext(Lagrange.Hosting.Gettext, "cold_start", msgid)
    end)
  end

  defp stopped(%{stack: stack, tenant: tenant}) do
    project =
      Ash.create!(Project, %{owner_ref: tenant.id, name: "cold"},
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
    hostname = "cold-#{System.unique_integer([:positive])}-#{suffix}.example.com"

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
    %{hostname: hostname, environment: environment, record: record}
  end
end
