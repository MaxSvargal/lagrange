defmodule LagrangeWeb.Shell.Settings.Notifications do
  @moduledoc """
  An organization's notifications region: one live switch per subject the
  product declares (`accounts/FR-048`).
  """
  @moduledoc tier: :public
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  alias Lagrange.Product.Declaration
  alias LagrangeWeb.Shell.SettingsCard

  @slug "organization-notifications"

  attr(:preferences, :map, required: true, doc: "`enabled` by subject, for the acting member.")
  attr(:except, :list, default: [], doc: "Declared subjects another surface offers.")
  attr(:wording, :map, default: %{}, doc: "`%{label, detail}` by subject.")
  attr(:inert_rows, :list, default: [], doc: "Marked rows with a `:control` tag and `:hint`.")
  attr(:description, :string, default: nil)

  @doc """
  The switch shows the acting member's own stored preference; it is not an
  organization policy. A subject with no wording is named after its atom.
  """
  def notifications(assigns) do
    wording =
      Map.merge(
        %{
          member_joined: %{
            label: gettext("Someone joins"),
            detail: gettext("Mail me when an invitation to this organization is accepted.")
          },
          payment_due: %{
            label: gettext("Payment due"),
            detail: gettext("Mail me before a prepaid plan period ends, until it is paid.")
          }
        },
        assigns.wording
      )

    rows =
      (Declaration.subject_names() -- assigns.except)
      |> Enum.map(&Map.put(Map.get(wording, &1, default_wording(&1)), :subject, &1))
      |> Kernel.++(assigns.inert_rows)

    cards =
      SettingsCard.resolve_controls(
        [%{title: gettext("Email"), rows: rows}],
        &SettingsCard.notification_control(&1, assigns.preferences)
      )

    partial? = Enum.any?(rows, &(not Map.has_key?(&1, :subject)))

    assigns =
      assigns
      |> assign(:slug, @slug)
      |> assign(
        :description,
        assigns.description || gettext("What this organization is told, and who is told.")
      )
      |> assign(:cards, cards)
      |> assign(:statement, if(partial?, do: SettingsCard.statement_for(cards)))
      |> assign(:mechanism, if(partial?, do: "partial"))

    ~H"""
    <SettingsCard.settings_section
      slug={@slug}
      title={gettext("Notifications")}
      description={@description}
      statement={@statement}
      mechanism={@mechanism}
    >
      <SettingsCard.settings_card :for={card <- @cards} title={card.title}>
        <:row
          :for={row <- card.rows}
          label={row.label}
          detail={row.detail}
          unbuilt={SettingsCard.unbuilt_control?(row.control)}
          hint={row[:hint]}
        >
          <SettingsCard.settings_control
            id={SettingsCard.control_id(@slug, row.label)}
            control={row.control}
          />
        </:row>
      </SettingsCard.settings_card>
    </SettingsCard.settings_section>
    """
  end

  defp default_wording(subject) do
    %{
      label: subject |> Atom.to_string() |> String.replace("_", " ") |> String.capitalize(),
      detail: nil
    }
  end
end
