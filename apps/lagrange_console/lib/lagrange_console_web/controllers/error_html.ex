defmodule LagrangeConsoleWeb.ErrorHTML do
  @moduledoc "Error pages: the status text and nothing else."
  use LagrangeConsoleWeb, :html

  def render(template, _assigns), do: Phoenix.Controller.status_message_from_template(template)
end
