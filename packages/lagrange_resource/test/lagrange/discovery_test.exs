defmodule Lagrange.DiscoveryTest do
  @moduledoc "One finder answers with the modules that have a behaviour or a function (`testing/FR-12204`)."
  # protects: testing/FR-12204, a module the finder leaves out is never run
  use ExUnit.Case, async: false

  defmodule Listener do
    @moduledoc false
    @callback listen(term()) :: term()
  end

  @app :lagrange_discovery_fixture

  @tag scenario: "testing/FR-12204/S4"
  @tag subject: "Lagrange.Discovery.modules/1"
  test "testing/FR-12204/S4 the finder answers with the modules that have the behaviour, each once and in order" do
    # The application lists both, and both are loaded too.
    first = define("First", "@behaviour #{inspect(Listener)}\ndef listen(_), do: :ok")
    second = define("Second", "@behaviour #{inspect(Listener)}\ndef listen(_), do: :ok")
    other = define("Other", "def listen(_), do: :ok\ndef __marked__(_), do: :ok")

    alone =
      define(
        "Alone",
        "def __marked__, do: :ok\ndefp __hidden__, do: __marked__()\ndef go, do: __hidden__()"
      )

    :ok = :application.load({:application, @app, modules: [second, other, first], vsn: ~c"1.0.0"})
    on_exit(fn -> :application.unload(@app) end)

    assert Lagrange.Discovery.modules(behaviour: Listener) == [first, second]
    assert Lagrange.Discovery.modules(exports: {:__marked__, 0}) == [alone]
    assert Lagrange.Discovery.modules(exports: {:__marked__, 1}) == [other]
    assert Lagrange.Discovery.modules(exports: {:__hidden__, 0}) == []
  end

  defp define(name, body) do
    name = "#{inspect(__MODULE__)}.#{name}"
    [{module, _}] = Code.compile_string("defmodule #{name} do\n@moduledoc false\n#{body}\nend")
    module
  end
end
