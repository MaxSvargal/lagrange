defmodule LagrangeWeb.ExportHTML do
  @moduledoc "The page an export link shows when it does not lead to the archive."
  @moduledoc tier: :internal
  use LagrangeWeb, :html

  embed_templates "export_html/*"
end
