defmodule Lagrange.Integrations.Senders.IntegrationFailing do
  @moduledoc """
  The sender of the platform subject `:integration_failing`
  (`platform/FR-293`): tells the organization's members who asked that a
  connection paused, with its name and the reason. The pause's effect
  sends it once, after the pause commits.
  """
  @moduledoc tier: :internal
  @behaviour Lagrange.Accounts.Notification.Sender

  use Gettext, backend: Lagrange.Accounts.Gettext

  @impl true
  def render(_user, %{name: name, reason: reason}) do
    %{
      title: dgettext("mail", "%{connection} is paused", connection: name),
      body:
        dgettext(
          "mail",
          "Deliveries through %{connection} stopped: %{reason}. Check its settings and credentials, then resume it.",
          connection: name,
          reason: reason
        ),
      case: "integration_failing:#{name}"
    }
  end
end
