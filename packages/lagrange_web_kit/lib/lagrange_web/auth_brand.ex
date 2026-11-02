defmodule LagrangeWeb.AuthBrand do
  @moduledoc """
  The identity banner's text, the product's name. `use Overrides` fixes its values at
  compile time and the name is on the product's definition, so this module answers the
  same call at run time.
  """

  alias AshAuthentication.Phoenix.Components.Banner

  @doc false
  @spec overrides() :: %{{module(), atom()} => String.t()}
  def overrides, do: %{{Banner, :text} => Lagrange.Platform.Config.product_name()}
end
