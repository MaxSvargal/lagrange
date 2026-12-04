defmodule LagrangeAdminWeb.ImageModelLiveTest do
  @moduledoc """
  `/agents/images` (`billing/FR-010`): an operator publishes an image model's
  next version, which is then in force with the previous in history; the
  `image.generate` profile opens in the agent editor.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest
  import LagrangeAdminWeb.OperatorFixtures

  setup %{conn: conn} do
    Lagrange.ModelAccess.publish_image_model!(
      %{
        model: "gemini-nano-banana-2.1",
        label: "Nano Banana 2.1",
        enabled: true,
        sizes: [:"1K", :"2K", :"4K"],
        input_usd_per_mtok: Decimal.new("1.50"),
        output_text_usd_per_mtok: Decimal.new("7.50"),
        output_image_usd_per_mtok: Decimal.new("30"),
        markup: Decimal.new(1),
        note: "shipped",
        author_id: Lagrange.ModelAccess.Seed.shipped_author()
      },
      authorize?: false
    )

    operator =
      Lagrange.Operators.grant_agent_configuration!(enrolled_operator(), authorize?: false)

    %{conn: sign_in(conn, operator)}
  end

  @tag subject: "LagrangeAdminWeb.ImageModelLive/raising-2-1-s-markup-publishes-version"
  test "raising 2.1's markup publishes version 2, with version 1 in history", ctx do
    {:ok, view, _html} = live(ctx.conn, "/agents/images")

    assert has_element?(view, "#models [data-model='gemini-nano-banana-2.1'][data-version='1']")

    view
    |> element("#models [data-model='gemini-nano-banana-2.1'] [data-action='edit']")
    |> render_click()

    view
    |> form("#publish-form", image_model: %{markup: "2.0", note: "cover the support cost"})
    |> render_submit()

    assert has_element?(view, "#models [data-model='gemini-nano-banana-2.1'][data-version='2']")
    assert has_element?(view, "#models [data-model='gemini-nano-banana-2.1']", "×2")
    assert has_element?(view, "#history [data-model='gemini-nano-banana-2.1'][data-version='1']")
  end

  @tag subject: "LagrangeAdminWeb.ImageModelLive/a-zero-markup-is-refused-naming-the"
  test "a zero markup is refused under its own field, the other prices kept", ctx do
    {:ok, view, _html} = live(ctx.conn, "/agents/images")

    view
    |> element("#models [data-model='gemini-nano-banana-2.1'] [data-action='edit']")
    |> render_click()

    view
    |> form("#publish-form", image_model: %{markup: "0", note: "free"})
    |> render_submit()

    assert LagrangeAdminKit.FieldErrors.under(view, "image_model[markup]") =~ "greater than"
    refute has_element?(view, "#publish-error")

    assert view |> element("#publish-form [name='image_model[input_usd_per_mtok]']") |> render() =~
             "1.50"
  end

  @tag subject: "LagrangeAdminWeb.ImageModelLive/the-image-generate-profile-opens-in-the"
  test "the image.generate profile opens in the agent editor", ctx do
    {:ok, view, _html} = live(ctx.conn, "/agents/images")

    assert {:ok, _profile, html} =
             view |> element("#image-profile") |> render_click() |> follow_redirect(ctx.conn)

    assert html =~ "image.generate"
  end
end
