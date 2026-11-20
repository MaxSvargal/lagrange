defmodule Lagrange.Platform.Test.NamedProduct do
  @moduledoc "A product that differs from the fixture by its name (`platform/FR-103`)."

  @spec named(String.t()) :: module()
  def named(name) do
    module = Module.concat(__MODULE__, "N" <> Base.encode16(name))

    if not Code.ensure_loaded?(module) do
      # The lock's requester is this process: `:global` grants a lock to every
      # caller sharing a requester id, so a name there let two tests in at once.
      :global.trans({{__MODULE__, name}, self()}, fn ->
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

        locales do
          locale(:ru,
            name: "\u{0420}\u{0443}\u{0441}\u{0441}\u{043A}\u{0438}\u{0439}",
            english: "Russian"
          )
        end
      end,
      Macro.Env.location(__ENV__)
    )
  end
end
