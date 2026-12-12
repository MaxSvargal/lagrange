defmodule LagrangeWeb.Live.IdlePageTest do
  @moduledoc "An open page leaves at its organization's idle deadline on its own timer (`accounts/FR-067`)."
  # protects: accounts/FR-067 -- a live page left open past the idle limit because nothing armed or moved its timer
  # Sync: named_process -- the product authority's answers live in one named table.
  use Lagrange.Platform.DataCase,
    async: false,
    reason: "the product authority's answers live in one named table"

  @moduletag :capture_log

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import LagrangeTestKit.Config, only: [with_config: 2]
  import LagrangeTestKit.Events, only: [listen: 1, assert_event: 2]

  alias AshAuthentication.{Info, Strategy}
  alias AshAuthentication.Plug.Helpers
  alias Lagrange.Accounts.{BoundSession, BoundSessions, User}
  alias Lagrange.Platform.Test.Authority
  alias Lagrange.Platform.Test.AuthorityProduct
  alias Lagrange.Platform.TestSupport.Generators

  @endpoint LagrangeWebKit.TestEndpoint

  @limit_ms 15 * 60_000

  setup_all do
    Authority.start()
  end

  setup do
    with_config(:lagrange_kernel, product: AuthorityProduct)

    tenant = Generators.Tenancy.active_tenant()
    {member, password} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(member, tenant)
    Authority.sign_in(tenant.id, :idle_after, Duration.new!(minute: 15))

    {:ok, signed_in} =
      Strategy.action(Info.strategy!(User, :password), :sign_in, %{
        "email" => member.email,
        "password" => password
      })

    token = signed_in.__metadata__.token
    :ok = BoundSessions.bound(member, tenant.id, token, nil)
    %{tenant: tenant, member: member, token: token}
  end

  # The session clock: the person's last recorded request is set so that
  # the deadline (`limit` plus the write interval after it) falls `ms` from
  # now.
  defp due_in(ctx, ms) do
    {:ok, jti} = BoundSessions.jti(ctx.token)
    back = @limit_ms + BoundSessions.interval() * 1_000 - ms

    BoundSession
    |> Ash.Query.for_read(:by_jti, %{jti: jti}, Lagrange.Scope.system_opts(ctx.tenant.id))
    |> Ash.read_one!()
    |> Ash.Seed.update!(%{last_request_at: DateTime.add(DateTime.utc_now(), -back, :millisecond)})
  end

  defp open(ctx) do
    {:ok, view, _html} =
      live_isolated(
        Plug.Conn.assign(build_conn(), :current_user, ctx.member),
        LagrangeWeb.Test.BoundSessionLive,
        session: %{"user_token" => ctx.token, "tenant_id" => ctx.tenant.id}
      )

    view
  end

  defp signs_in?(token) do
    match?(
      {:ok, _},
      Helpers.authenticate_resource_from_session(User, %{"user_token" => token}, User, [])
    )
  end

  # Milliseconds from now to the session's idle deadline.
  defp deadline_in(ctx) do
    {:ok, deadline} = BoundSessions.due(ctx.tenant.id, ctx.token)
    DateTime.diff(deadline, DateTime.utc_now(), :millisecond)
  end

  @tag scenario: "accounts/FR-067/S1"
  test "a page left open with nothing sent leaves at the deadline", ctx do
    due_in(ctx, 400)
    view = open(ctx)

    # Nothing is sent to the page: no event, no request, no timer message.
    assert render(view) =~ "bound"
    # An isolated page has no address of its own; a routed one goes to itself.
    assert_redirect(view, "/", 5_000)
    refute signs_in?(ctx.token)
  end

  @tag scenario: "accounts/FR-067/S2"
  test "an event moves the deadline to a full limit after it", ctx do
    due_in(ctx, 400)
    view = open(ctx)
    assert deadline_in(ctx) <= 400

    tenant_id = ctx.tenant.id
    listen([:lagrange, :accounts, :binding, :seen])
    render_click(view, "touch", %{})
    assert_event([:lagrange, :accounts, :binding, :seen], %{tenant_id: ^tenant_id})

    # The old deadline passes with the page still open.
    %{proxy: {ref, _topic, _proxy}} = view
    refute_receive {^ref, {:redirect, _topic, _to}}, 1_000
    assert render(view) =~ "bound"
    assert signs_in?(ctx.token)

    # The deadline now falls a full limit after the event.
    assert deadline_in(ctx) > @limit_ms
  end
end
