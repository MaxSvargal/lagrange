defmodule LagrangeAdminWeb.AdminPageTest do
  use ExUnit.Case, async: true

  import Phoenix.Component
  import Phoenix.LiveViewTest

  alias LagrangeAdminWeb.Layouts

  @step_up %{error: nil, passkey?: false, code?: true, reason: "Change a setting."}

  defp base do
    %{
      socket: %Phoenix.LiveView.Socket{router: LagrangeAdminKit.Router},
      flash: %{},
      sidebar_open: true,
      preferences_manifest: nil,
      current_url: "http://localhost/"
    }
  end

  defp page(extra) do
    assigns = Map.merge(base(), extra)

    html(~H"""
    <Layouts.admin_page
      socket={@socket}
      flash={@flash}
      sidebar_open={@sidebar_open}
      preferences_manifest={@preferences_manifest}
      current_url={@current_url}
      {Map.take(assigns, [:fluid?, :step_up])}
    >
      body
    </Layouts.admin_page>
    """)
  end

  defp html(rendered), do: rendered |> rendered_to_string() |> String.replace(~r/\s+/, " ")

  defp shell(extra) do
    assigns = Map.merge(%{fluid?: false, step_up: nil}, Map.merge(base(), extra))

    html(~H"""
    <Layouts.admin
      socket={@socket}
      flash={@flash}
      fluid?={@fluid?}
      live_resource={nil}
      sidebar_open={@sidebar_open}
      preferences_manifest={@preferences_manifest}
      current_url={@current_url}
      step_up={@step_up}
    >
      body
    </Layouts.admin>
    """)
  end

  test "the page component renders the shell with the defaults" do
    assert page(%{}) == shell(%{})
  end

  test "fluid and step_up pass through to the shell" do
    assert page(%{fluid?: true}) == shell(%{fluid?: true})
    refute page(%{}) =~ "step-up-prompt"
    assert page(%{step_up: @step_up}) =~ ~s(id="step-up-prompt")
    assert shell(%{step_up: @step_up}) =~ ~s(id="step-up-prompt")
  end
end
