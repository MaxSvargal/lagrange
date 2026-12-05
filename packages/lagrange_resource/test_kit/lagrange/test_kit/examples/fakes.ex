if Mix.env() == :test do
  defmodule Lagrange.Examples.Fakes do
    @moduledoc """
    The port fakes an example scripts, from `config :lagrange_engine, Lagrange.Examples,
    fakes: [{Port, Fake}]`, each an `Lagrange.Fake`; `generators:` names the
    namespace of the product's per-context generators; `fields:` the module
    whose `fields/1` draws a resource's fields its type cannot
    (`Lagrange.Examples.Generator.borrowed/2`). An example's script for a
    port maps the fake's keys to their scripts (`verification/FR-007`).
    """
    @moduledoc tier: :internal

    @doc "Resets the calling test's scripts in every configured fake, then scripts the example's `fakes`."
    @spec prepare([{module(), term()}]) :: :ok
    def prepare(scripts) do
      fakes = configured()
      Enum.each(fakes, fn {_port, fake} -> fake.reset() end)

      Enum.each(scripts, fn {port, script} ->
        case List.keyfind(fakes, port, 0) do
          {^port, fake} ->
            Enum.each(script, fn {key, value} -> fake.script(key, value) end)

          nil ->
            raise ArgumentError,
                  "no fake is configured for #{inspect(port)} under :lagrange_engine, Lagrange.Examples"
        end
      end)
    end

    @doc false
    @spec configured() :: [{module(), module()}]
    def configured, do: Keyword.get(options(), :fakes, [])

    @doc false
    @spec options() :: keyword()
    def options, do: Lagrange.Config.get_env(:lagrange_engine, Lagrange.Examples, [])
  end
end
