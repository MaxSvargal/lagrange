defmodule OrderCore.SourceCase do
  @moduledoc """
  The contract suite every limited source passes, over a store with one
  unit of `ref` listed:

      defmodule MySourceTest do
        use OrderCore.SourceCase, source: MySource

        def put(store, ref),
          do: MySource.put(store, ref, %{amount: 900, currency: "USD", title: "Cup", count: 1})
      end

  `tags` tags every case (`[:postgres]`, say). `put/2` lists one unit of a ref in a fresh store; `store/0`, when the
  test module defines it, answers that store (a memory store otherwise). The
  cases: a hold then a release frees the unit; a release twice is one
  release; a hundred concurrent holds of the last unit give one success.
  """

  alias OrderCore.Store

  defmacro __using__(opts) do
    quote bind_quoted: [opts: opts] do
      use ExUnit.Case, async: true

      for tag <- Keyword.get(opts, :tags, []), do: @moduletag(tag)

      @source_case %{source: Keyword.fetch!(opts, :source)}

      setup do
        store =
          if function_exported?(__MODULE__, :store, 0),
            do: apply(__MODULE__, :store, []),
            else: OrderCore.Store.Memory.start()

        :ok = apply(__MODULE__, :put, [store, "unit"])
        %{store: store}
      end

      test "#{inspect(@source_case.source)}: a hold then a release frees the unit", %{
        store: store
      } do
        assert OrderCore.SourceCase.hold(store, @source_case.source, "a") == :ok
        assert {:error, _} = OrderCore.SourceCase.hold(store, @source_case.source, "b")
        assert OrderCore.SourceCase.release(store, @source_case.source, "a") == :ok
        assert OrderCore.SourceCase.hold(store, @source_case.source, "b") == :ok
      end

      test "#{inspect(@source_case.source)}: a release twice is one release", %{store: store} do
        assert OrderCore.SourceCase.hold(store, @source_case.source, "a") == :ok
        assert OrderCore.SourceCase.release(store, @source_case.source, "a") == :ok
        assert OrderCore.SourceCase.release(store, @source_case.source, "a") == :ok
        assert OrderCore.SourceCase.hold(store, @source_case.source, "b") == :ok
        assert {:error, _} = OrderCore.SourceCase.hold(store, @source_case.source, "c")
      end

      test "#{inspect(@source_case.source)}: a hundred holds of the last unit give one", %{
        store: store
      } do
        results =
          1..100
          |> Task.async_stream(&OrderCore.SourceCase.hold(store, @source_case.source, "o#{&1}"),
            max_concurrency: 100
          )
          |> Enum.map(fn {:ok, result} -> result end)

        assert Enum.count(results, &(&1 == :ok)) == 1
      end
    end
  end

  @doc false
  def hold(store, source, order_id), do: run(store, &source.hold("unit", 1, order_id, &1))

  @doc false
  def release(store, source, order_id), do: run(store, &source.release("unit", 1, order_id, &1))

  defp run(store, fun) do
    case Store.transaction(store, &wrap(fun.(&1))) do
      {:ok, :ok} -> :ok
      error -> error
    end
  end

  defp wrap(:ok), do: {:ok, :ok}
  defp wrap(error), do: error
end
