defmodule LagrangeAdminWeb.SessionHTML do
  @moduledoc "The operator sign-in templates."
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :html

  embed_templates "session_html/*"
end
