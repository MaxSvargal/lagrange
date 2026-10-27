defmodule Lagrange.TestKitWeb.Fixture.ErrorHTML do
  @moduledoc "The fixture product's error page: the status's reason phrase."

  def render(template, _assigns), do: Phoenix.Controller.status_message_from_template(template)
end
