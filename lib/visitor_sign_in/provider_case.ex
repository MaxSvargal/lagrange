if Code.ensure_loaded?(ExUnit.CaseTemplate) do
  defmodule VisitorSignIn.ProviderCase do
    @moduledoc """
    The contract suite every provider passes (`accounts/FR-097`). A test
    module uses it and defines `answer(context)`, which makes one fresh,
    valid answer and answers `{params, ctx}` to finish it under:

        defmodule MyProviderTest do
          use VisitorSignIn.ProviderCase, provider: MyProvider, ttl: 900

          def answer(context), do: {params, ctx}
        end

    The suite finishes an answer twice, past its time, and with each field
    altered in its last byte; `violations/3` answers which of these a
    provider lets through.
    """

    use ExUnit.CaseTemplate

    using opts do
      provider = Keyword.fetch!(opts, :provider)
      ttl = Keyword.fetch!(opts, :ttl)

      quote do
        @tag scenario: "accounts/FR-097/S1"
        test "accounts/FR-097/S1: an answer used twice", context do
          {params, ctx} = __MODULE__.answer(context)
          assert {:ok, %{provider: _, subject: _}} = unquote(provider).finish(params, ctx)
          assert {:error, :replayed} = unquote(provider).finish(params, ctx)
        end

        @tag scenario: "accounts/FR-097/S2"
        test "accounts/FR-097/S2: an altered answer", context do
          {params, _ctx} = __MODULE__.answer(context)

          for field <- Map.keys(params) do
            {params, ctx} = __MODULE__.answer(context)
            altered = VisitorSignIn.ProviderCase.alter(params, field)
            assert {:error, :invalid} = unquote(provider).finish(altered, ctx), "#{field} altered"
          end
        end

        test "an answer past its time", context do
          {params, ctx} = __MODULE__.answer(context)
          late = Map.put(ctx, :now, VisitorSignIn.now(ctx) + unquote(ttl) + 1)
          assert {:error, :expired} = unquote(provider).finish(params, late)
        end
      end
    end

    @doc "`params` with the last byte of `field` changed."
    @spec alter(map(), term()) :: map()
    def alter(params, field) do
      Map.update!(params, field, fn value ->
        value = to_string(value)
        {head, last} = String.split_at(value, -1)
        head <> if(last == "0", do: "1", else: "0")
      end)
    end

    @doc """
    The cases `provider` lets through, of `:replay`, `:alter` and `:expiry`,
    with `answer` making a fresh `{params, ctx}` and `ttl` its time in seconds.
    """
    @spec violations(module(), (-> {map(), map()}), pos_integer()) :: [:replay | :alter | :expiry]
    def violations(provider, answer, ttl) do
      [
        replay: fn ->
          {params, ctx} = answer.()

          match?({:ok, _}, provider.finish(params, ctx)) and
            provider.finish(params, ctx) == {:error, :replayed}
        end,
        alter: fn ->
          {params, _ctx} = answer.()

          Enum.all?(Map.keys(params), fn field ->
            {params, ctx} = answer.()
            provider.finish(alter(params, field), ctx) == {:error, :invalid}
          end)
        end,
        expiry: fn ->
          {params, ctx} = answer.()

          provider.finish(params, Map.put(ctx, :now, VisitorSignIn.now(ctx) + ttl + 1)) ==
            {:error, :expired}
        end
      ]
      |> Enum.reject(fn {_case, holds?} -> holds?.() end)
      |> Enum.map(fn {name, _holds?} -> name end)
    end
  end
end
