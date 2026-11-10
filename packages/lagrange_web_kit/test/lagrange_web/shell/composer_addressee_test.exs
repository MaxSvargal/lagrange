defmodule LagrangeWeb.Shell.ComposerAddresseeTest do
  @moduledoc """
  The composer's addressee tag: drawn only when the product gives the
  addressee a label, and always posted with the form.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- the composer addresses a sentence to whom the tag says

  import Phoenix.LiveViewTest

  alias LagrangeWeb.Shell.Composer

  @endpoint LagrangeWebKit.TestEndpoint

  defmodule ComposerLive do
    @moduledoc false
    use Phoenix.LiveView

    def mount(_params, session, socket) do
      Gettext.put_locale(LagrangeWeb.Gettext, session["locale"])

      {:ok,
       socket
       |> assign(:addressee, session["addressee"])
       |> assign(:form, Phoenix.Component.to_form(%{"instruction" => ""}, as: :run))
       |> allow_upload(:attachment, accept: :any, max_entries: 1)}
    end

    def render(assigns) do
      ~H"""
      <Composer.composer
        position={:docked}
        composer_form={@form}
        upload={@uploads.attachment}
        addressee={@addressee}
      />
      """
    end
  end

  defp composer(addressee, locale \\ "en") do
    {:ok, _view, html} =
      live_isolated(Phoenix.ConnTest.build_conn(), ComposerLive,
        session: %{"addressee" => addressee, "locale" => locale}
      )

    LazyHTML.from_fragment(html)
  end

  defp attribute(node, name), do: node |> LazyHTML.attribute(name) |> List.first()

  @tag scenario: "web-shell/FR-443/S1"
  test "an addressee with no label draws no tag and the form still posts it" do
    html = composer(%{addressee: "design-1", label: nil, value: "", mentions: []})

    assert html |> LazyHTML.query(~s|[data-part="addressee-tag"]|) |> Enum.empty?()
    refute LazyHTML.text(html) =~ "To:"

    shown = LazyHTML.query(html, ~s|input[name="shown_addressee"]|)
    assert attribute(shown, "value") == "design-1"
  end

  @tag scenario: "web-shell/FR-443/S2"
  test "a label is a tag that reads To: and the label, translated in Russian" do
    addressee = %{addressee: "design-1", label: "Design 1", value: "", mentions: []}

    tag = composer(addressee) |> LazyHTML.query(~s|[data-part="addressee-tag"]|)
    assert tag |> LazyHTML.text() |> String.trim() =~ "To: Design 1"
    assert attribute(tag, "data-addressee") == "design-1"

    russian = composer(addressee, "ru") |> LazyHTML.query(~s|[data-part="addressee-tag"]|)

    assert russian |> LazyHTML.text() |> String.trim() =~
             String.replace(ru("To: %{addressee}"), "%{addressee}", "Design 1")
  end

  defp ru(msgid) do
    translated =
      Gettext.with_locale(LagrangeWeb.Gettext, "ru", fn ->
        Gettext.dgettext(LagrangeWeb.Gettext, "default", msgid)
      end)

    refute translated == msgid
    translated
  end
end
