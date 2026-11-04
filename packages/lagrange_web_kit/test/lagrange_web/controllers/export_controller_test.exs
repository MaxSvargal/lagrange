defmodule LagrangeWeb.ExportControllerTest do
  @moduledoc "`GET /exports/:token`, the link an organization's export mails (`tenancy/FR-031`, `platform/FR-094`)."
  use Lagrange.Platform.DataCase, async: true

  import Phoenix.ConnTest
  import Plug.Conn

  require Ash.Query

  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Tenancy.ExportDownload
  alias Lagrange.Tenancy.ExportRun

  @endpoint LagrangeWebKit.TestEndpoint

  setup do
    {tenant, _scope} = Generators.Tenancy.tenant_with_scope()
    {member, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(member, tenant)

    %{tenant: tenant, member: confirmed(member)}
  end

  defp confirmed(user), do: Ash.Seed.update!(user, %{confirmed_at: DateTime.utc_now()})

  defp finished_export(tenant, recipients \\ [], link_expires_at \\ tomorrow()) do
    token = Base.url_encode64(:crypto.strong_rand_bytes(24), padding: false)

    run =
      Ash.Seed.seed!(ExportRun, %{
        tenant_id: tenant.id,
        trigger: :requested,
        state: :finished,
        recipients: recipients,
        token_hash: :sha256 |> :crypto.hash(token) |> Base.encode16(case: :lower),
        link_expires_at: link_expires_at,
        expires_at: DateTime.add(DateTime.utc_now(), 7, :day),
        finished_at: DateTime.utc_now()
      })

    {run, token}
  end

  defp tomorrow, do: DateTime.add(DateTime.utc_now(), 1, :day)

  defp signed_in(user) do
    build_conn()
    |> Plug.Test.init_test_session(%{})
    |> AshAuthentication.Plug.Helpers.store_in_session(user)
  end

  defp downloads(run) do
    ExportDownload
    |> Ash.Query.filter(export_id == ^run.id)
    |> Ash.read!(authorize?: false)
  end

  @tag scenario: "platform/FR-094/S2"
  test "the tenant's member receives the archive and anyone else is refused",
       %{tenant: tenant, member: member} do
    {run, token} = finished_export(tenant)
    {stranger, _password} = Generators.Accounts.user()

    conn = get(signed_in(confirmed(stranger)), "/exports/#{token}")

    assert html_response(conn, 403) =~ "This export is not available to you"
    assert downloads(run) == []

    conn = get(signed_in(member), "/exports/#{token}")

    assert redirected_to(conn) =~ "archive.zip"
    assert get_resp_header(conn, "referrer-policy") == ["no-referrer"]
    assert get_resp_header(conn, "cache-control") == ["no-store"]

    assert [download] = downloads(run)
    assert download.user_id == member.id
    assert download.ip == "127.0.0.1"
  end

  test "an address the export was mailed to receives it after leaving the organization",
       %{tenant: tenant} do
    {former, _password} = Generators.Accounts.user()
    {_run, token} = finished_export(tenant, [to_string(former.email)])

    conn = get(signed_in(confirmed(former)), "/exports/#{token}")

    assert redirected_to(conn) =~ "archive.zip"
  end

  test "a signed-out visitor is sent to sign in and brought back", %{tenant: tenant} do
    {run, token} = finished_export(tenant)

    conn = get(build_conn(), "/exports/#{token}")

    assert redirected_to(conn) == "/?identity=sign-in"
    assert get_session(conn, :return_to) == "/exports/#{token}"
    assert downloads(run) == []
  end

  @tag subject: "tenancy/FR-031/an-expired-export-link-says-it-expired"
  test "a link past its 24 hours shows that it expired and records no download",
       %{tenant: tenant, member: member} do
    {run, token} = finished_export(tenant, [], DateTime.add(DateTime.utc_now(), -1, :second))

    conn = get(signed_in(member), "/exports/#{token}")

    assert html_response(conn, 410) =~ "This export link has expired"
    assert downloads(run) == []
  end

  @tag subject: "tenancy/FR-031/an-unknown-export-link-says-it-expired"
  test "a link that names no archive reads the same", %{member: member} do
    conn = get(signed_in(member), "/exports/not-a-token")

    assert html_response(conn, 410) =~ "This export link has expired"
  end
end
