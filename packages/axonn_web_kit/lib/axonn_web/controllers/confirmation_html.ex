defmodule AxonnWeb.ConfirmationHTML do
  @moduledoc "The self-submitting confirmation page. See `AxonnWeb.ConfirmationController`."
  use AxonnWeb, :html

  embed_templates "confirmation_html/*"
end
