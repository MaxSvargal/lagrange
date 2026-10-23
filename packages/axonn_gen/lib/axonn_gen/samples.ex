defmodule AxonnGen.Samples do
  @moduledoc """
  Writes `test/support/samples.ex` once: the `<App>Web.Samples` module the
  generated tests seed rows with, filling every attribute a row cannot be
  saved without.
  """

  @path "test/support/samples.ex"

  def path, do: @path

  if Code.ensure_loaded?(Igniter) do
    def ensure(igniter) do
      if Igniter.exists?(igniter, "test/support/samples.exs"),
        do: igniter,
        else: AxonnGen.create_once(igniter, @path, source(AxonnGen.web(igniter)))
    end
  end

  @doc "The samples module of the web module `web`."
  def source(web) do
    """
    defmodule #{inspect(Module.concat(web, Samples))} do
      @moduledoc "Rows for tests: every attribute a row needs, then the test's own values."

      defdelegate seed!(resource, attrs), to: AxonnTestKit.Seed
      defdelegate required(resource), to: AxonnTestKit.Seed
    end
    """
  end
end
