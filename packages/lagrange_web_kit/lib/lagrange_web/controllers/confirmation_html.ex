defmodule LagrangeWeb.ConfirmationHTML do
  @moduledoc "The self-submitting confirmation page. See `LagrangeWeb.ConfirmationController`."
  @moduledoc tier: :internal
  use LagrangeWeb, :html

  embed_templates "confirmation_html/*"
end
