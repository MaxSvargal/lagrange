defmodule LagrangeAdminWeb.ProductAdmin do
  @moduledoc """
  The declaration a product makes of its admin (`admin-console/FR-059`): its
  sidebar pages, the sections it adds to the run page and the previews it
  adds to the prompt page. The mounting endpoint's `:product_admin` names the
  declaring module; `LagrangeAdminWeb.ProductAdmin.Info` reads it at run time.
  """
  @moduledoc tier: :extension
  use Spark.Dsl, default_extensions: [extensions: [LagrangeAdminWeb.ProductAdmin.Dsl]]
end
