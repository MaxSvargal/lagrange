if Mix.env() == :test do
  defmodule Axonn.Examples.Fakes do
    @moduledoc """
    The port fakes an example scripts, from `config :axonn_engine, Axonn.Examples,
    fakes: [{Port, Fake}]`, each an `Axonn.Fake`; `generators:` names the
    namespace of the product's per-context generators. An example's script for a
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
                  "no fake is configured for #{inspect(port)} under :axonn_engine, Axonn.Examples"
        end
      end)
    end

    @doc false
    @spec configured() :: [{module(), module()}]
    def configured, do: Keyword.get(options(), :fakes, [])

    @doc false
    @spec options() :: keyword()
    def options, do: Axonn.Config.get_env(:axonn_engine, Axonn.Examples, [])
  end
end
