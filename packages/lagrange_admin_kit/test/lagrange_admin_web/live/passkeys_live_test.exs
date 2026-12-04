defmodule LagrangeAdminWeb.PasskeysLiveTest do
  use LagrangeAdminKit.ConnCase, async: true

  # guards: operators/FR-014 operators/FR-008

  import Phoenix.LiveViewTest
  import LagrangeAdminWeb.OperatorFixtures

  alias Lagrange.Test.SoftAuthenticator, as: Soft

  @moduletag given: [:operator]
  @moduletag signed_in: :operator
  setup %{operator: operator} do
    soft = Soft.new(user_handle: operator.id)
    {:ok, passkey} = register(operator, soft)

    %{soft: soft, passkey: passkey}
  end

  defp rp do
    {:ok, rp} = Lagrange.Passkeys.relying_party(:admin)
    rp
  end

  defp ceremony, do: [origin: rp().origin, rp_id: rp().id]

  defp bytes(b64), do: Base.url_decode64!(b64, padding: false)

  defp register(operator, soft) do
    {:ok, %{"challengeId" => id, "publicKey" => options}} =
      Lagrange.Operators.passkey_registration(operator)

    response = Soft.attestation(soft, bytes(options["challenge"]), ceremony())
    stepped = Ash.Resource.put_metadata(operator, :stepped_up_at, DateTime.utc_now())
    Lagrange.Operators.register_operator_passkey(id, response, actor: stepped)
  end

  defp step_up_with(view, soft) do
    view |> element("#step-up-passkey") |> render_click()
    assert_push_event(view, "admin:passkey-get", %{"challengeId" => id, "publicKey" => options})
    assertion = Soft.assertion(soft, bytes(options["challenge"]), ceremony())

    render_hook(view, "admin:step-up-passkey-done", %{
      "challengeId" => id,
      "credential" => assertion
    })
  end

  defp rows(view),
    do:
      view
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("[data-passkey-id]")
      |> Enum.count()

  @tag subject: "LagrangeAdminWeb.PasskeysLive/adding-asks-for-a-step-up-the"
  test "adding asks for a step-up, the operator's passkey confirms it, and the add runs", ctx do
    {:ok, view, _html} = live(ctx.conn, "/passkeys")
    assert rows(view) == 1

    view |> element("#operator-passkeys-add") |> render_click()
    assert has_element?(view, "#step-up-passkey", "Use your passkey")
    assert has_element?(view, "#step-up-form")

    step_up_with(view, ctx.soft)
    refute has_element?(view, "#step-up-prompt")
    assert_push_event(view, "admin:stepped-up", %{token: _token})

    assert_push_event(view, "passkey:create", %{"challengeId" => id, "publicKey" => options})
    second = Soft.new(user_handle: ctx.operator.id)
    response = Soft.attestation(second, bytes(options["challenge"]), ceremony())
    render_hook(view, "passkey:created", %{"challengeId" => id, "credential" => response})

    assert has_element?(view, "#operator-passkeys-status", "Added")
    assert rows(view) == 2
  end

  @tag subject: "LagrangeAdminWeb.PasskeysLive/another-operator-s-passkey-confirms-no-step"
  test "another operator's passkey confirms no step-up, and nothing is added", ctx do
    other = enrolled_operator()
    theirs = Soft.new(user_handle: other.id)
    {:ok, _passkey} = register(other, theirs)

    {:ok, view, _html} = live(ctx.conn, "/passkeys")
    view |> element("#operator-passkeys-add") |> render_click()

    step_up_with(view, theirs)
    assert has_element?(view, "#step-up-error", "could not confirm it is you")
    refute_push_event(view, "passkey:create", %{})
    assert rows(view) == 1
  end

  @tag subject: "LagrangeAdminWeb.PasskeysLive/a-closed-passkey-prompt-leaves-the-step"
  test "a closed passkey prompt leaves the step-up open and says so", ctx do
    {:ok, view, _html} = live(ctx.conn, "/passkeys")
    view |> element("#operator-passkeys-add") |> render_click()
    view |> element("#step-up-passkey") |> render_click()

    render_hook(view, "admin:step-up-passkey-failed", %{"name" => "NotAllowedError"})
    assert has_element?(view, "#step-up-error", "No passkey was used")
  end

  @tag subject: "LagrangeAdminWeb.PasskeysLive/removing-asks-to-confirm-then-for-a"
  test "removing asks to confirm, then for a step-up, then removes", ctx do
    {:ok, view, _html} = live(ctx.conn, "/passkeys")

    view |> element("[data-passkey-id] button", "Remove") |> render_click()
    assert has_element?(view, "#operator-passkey-remove-confirm", ctx.passkey.name)

    view |> element("#operator-passkey-remove-confirm button", "Remove") |> render_click()
    assert has_element?(view, "#step-up-prompt")
    assert rows(view) == 1

    view |> form("#step-up-form", %{totp_code: code(ctx.operator.email, 1)}) |> render_submit()
    assert has_element?(view, "#operator-passkeys-status", "Removed #{ctx.passkey.name}")
    assert rows(view) == 0
  end

  @tag subject: "LagrangeAdminWeb.PasskeysLive/renaming-needs-no-step-up"
  test "renaming needs no step-up", ctx do
    {:ok, view, _html} = live(ctx.conn, "/passkeys")

    view
    |> form("#operator-passkey-rename-#{ctx.passkey.id}", %{name: "Desk key"})
    |> render_submit()

    assert has_element?(view, "[data-part=passkey-name]", "Desk key")
    refute has_element?(view, "#step-up-prompt")
  end

  @tag subject: "LagrangeAdminWeb.PasskeysLive/a-passkey-only-operator-s-prompt-offers"
  test "a passkey-only operator's prompt offers the passkey and no code field" do
    html =
      render_component(&LagrangeAdminWeb.AdminLayout.step_up_prompt/1,
        step_up: %{event: "add", params: %{}, error: nil, passkey?: true, code?: false}
      )

    assert html =~ ~s(id="step-up-passkey")
    refute html =~ ~s(id="step-up-form")
  end

  @tag subject: "LagrangeAdminWeb.PasskeysLive/a-failed-ceremony-names-the-browser-s-reason"
  test "a failed ceremony names the browser's reason", ctx do
    {:ok, view, _html} = live(ctx.conn, "/passkeys")

    render_hook(view, "passkey:failed", %{"name" => "InvalidStateError"})

    assert has_element?(
             view,
             "#operator-passkeys-status",
             "No passkey was added: this device already has one here."
           )

    render_hook(view, "passkey:failed", %{"name" => "NotAllowedError"})

    assert has_element?(
             view,
             "#operator-passkeys-status",
             "No passkey was added: the prompt was closed."
           )
  end
end
