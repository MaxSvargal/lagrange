defmodule LagrangeWeb.Shell do
  @moduledoc """
  The studio shell (`web-shell/FR-401`): the product-neutral studio a product
  draws its screens with. Its modules name the engine, the shared resource
  and tracing modules and `LagrangeWeb.Gettext`, and nothing of a product;
  routes, paths, account data and product panes reach it as assigns, slots
  and registered modules.
  """
  @moduledoc tier: :public
  use Boundary, deps: [LagrangeWeb], exports: :all
end
