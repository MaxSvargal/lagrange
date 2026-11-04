defmodule LagrangeAdminWeb.ErrorHTML do
  @moduledoc """
  Renders HTML error pages as plain status text ("404.html" becomes
  "Not Found").
  """
  @moduledoc tier: :public
  use LagrangeAdminWeb, :html

  def render(template, _assigns) do
    Phoenix.Controller.status_message_from_template(template)
  end
end
