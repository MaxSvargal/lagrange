defmodule LagrangeWeb.InvitationHTML do
  @moduledoc """
  The invitation page's renderings: `#invitation` with a `data-state`, and
  `#invitation-unavailable` (`accounts/FR-023/S1`).
  """
  @moduledoc tier: :internal
  use LagrangeWeb, :html

  alias LagrangeWeb.Shell.UI.Button

  embed_templates "invitation_html/*"

  @doc """
  An expiry a person reads, in UTC.
  """
  def readable(%DateTime{} = at), do: Calendar.strftime(at, "%-d %B %Y, %H:%M UTC")

  def state_message(:already_accepted),
    do: gettext("This invitation has already been accepted.")

  def state_message(:superseded),
    do: gettext("A newer invitation replaced this one. Open the link in the latest email.")

  def state_message(:expired),
    do: gettext("This invitation has expired. Ask whoever invited you to send a new one.")

  def state_message(:failed),
    do:
      gettext("The invitation was not accepted, and nothing was changed. Try again in a moment.")

  def state_message(_tenant_state),
    do: gettext("This organization is not accepting members right now.")
end
