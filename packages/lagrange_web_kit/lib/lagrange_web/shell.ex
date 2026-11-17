defmodule LagrangeWeb.Shell do
  @moduledoc """
  The boundary of the kit's shared shell utilities (`web-shell/FR-444`):
  they name the engine, the shared resource and tracing modules, and
  nothing of a product.
  """
  @moduledoc tier: :public
  use Boundary, deps: [LagrangeWeb], exports: :all
end
