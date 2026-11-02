defmodule Lagrange.Platform.Test.NamedProduct do
  @moduledoc "A product that differs from the fixture by its name (`platform/FR-069`)."

  @spec named(String.t()) :: module()
  def named(name) do
    module = Module.concat(__MODULE__, "N" <> Base.encode16(name))

    if not Code.ensure_loaded?(module) do
      :global.trans({__MODULE__, name}, fn ->
        if not Code.ensure_loaded?(module), do: define(module, name)
      end)
    end

    module
  end

  defp define(module, name) do
    Module.create(
      module,
      quote do
        use Lagrange.Product

        identity do
          name(unquote(name))
          theme(:fixture)
          currency(:usd)
        end
      end,
      Macro.Env.location(__ENV__)
    )
  end
end
