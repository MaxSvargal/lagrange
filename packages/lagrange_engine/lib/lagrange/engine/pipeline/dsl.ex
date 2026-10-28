defmodule Lagrange.Engine.Pipeline.Dsl do
  @moduledoc """
  The former name of `Lagrange.Engine.Flow` (`engine/FR-399`): `use` it and
  the module is declared through `Lagrange.Engine.Flow`, with one compile
  warning naming the replacement. Removed in the next pin.
  """
  @moduledoc tier: :extension

  defmacro __using__(opts) do
    IO.warn(
      "use Lagrange.Engine.Pipeline.Dsl is deprecated; use Lagrange.Engine.Flow instead",
      __CALLER__
    )

    quote do
      use Lagrange.Engine.Flow, unquote(opts)
    end
  end
end
