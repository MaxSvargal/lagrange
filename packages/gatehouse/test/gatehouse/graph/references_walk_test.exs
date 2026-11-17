defmodule Gatehouse.Graph.ReferencesWalkTest do
  @moduledoc """
  A walk over several namespaces reads a file the way a walk over one does:
  one parse, whatever the number of namespaces. The dependency check walks
  every lib file under every top namespace the repository defines.
  """
  # guards: walking N namespaces parses the file N times, which put the
  # dependency check past its timeout
  # Sync: node_global -- the call trace pattern on Code.string_to_quoted!/1 is node-global.
  use ExUnit.Case, async: false

  alias Gatehouse.Graph.References

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A process cannot be its own tracer, so a collector counts the calls.
  defp parses(fun) do
    test = self()

    collector =
      spawn_link(fn ->
        receive do
          :count -> send(test, {:parses, count()})
        end
      end)

    :erlang.trace(test, true, [:call, {:tracer, collector}])
    :erlang.trace_pattern({Code, :string_to_quoted!, :_}, true, [:global])

    try do
      fun.()
    after
      :erlang.trace(test, false, [:call])
      :erlang.trace_pattern({Code, :string_to_quoted!, :_}, false, [:global])
    end

    ref = :erlang.trace_delivered(test)
    assert_receive {:trace_delivered, ^test, ^ref}
    send(collector, :count)
    assert_receive {:parses, n}
    n
  end

  defp count(n \\ 0) do
    receive do
      {:trace, _, :call, {Code, :string_to_quoted!, _}} -> count(n + 1)
    after
      0 -> n
    end
  end

  @tag subject: "Gatehouse.Graph.References/one-parse-for-many-namespaces"
  test "walking a list of namespaces parses the file once and finds what each walk finds",
       %{tmp_dir: dir} do
    path = Path.join(dir, "a_#{System.unique_integer([:positive])}.ex")

    File.write!(path, """
    defmodule Shop.A do
      alias Shop.{B, C}
      alias Billing.Ledger
      def x, do: {B.x(), C.x(), Ledger.Entry.x(), Module.concat([Stock, "Item"])}
    end
    """)

    namespaces = [Shop, Billing, Stock, Nothing]

    assert parses(fn -> References.walk(path, namespaces) end) == 1

    assert References.walk(path, namespaces) ==
             Enum.flat_map(namespaces, &References.walk(path, &1))
  end
end
