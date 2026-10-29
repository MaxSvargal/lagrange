if Mix.env() == :test do
  defmodule Lagrange.TestKit.PoolSize do
    @moduledoc """
    A test repo's pool size (`testing/FR-060`): the run's `max_cases` plus a
    reserve, unless `LAGRANGE_TEST_POOL_SIZE` (or, for one pin, `AXONN_TEST_POOL_SIZE`)
    sets it.
    """

    use Boundary, top_level?: true, check: [in: false, out: false]

    @reserve 8

    @doc "The connections kept beyond `max_cases`."
    @spec reserve() :: pos_integer()
    def reserve, do: @reserve

    @spec size(map(), [String.t()]) :: pos_integer()
    def size(env \\ System.get_env(), argv \\ System.argv()) do
      case env["LAGRANGE_TEST_POOL_SIZE"] || env["AXONN_TEST_POOL_SIZE"] do
        nil -> max_cases(env, argv) + @reserve
        value -> String.to_integer(value)
      end
    end

    @doc "`--max-cases` in `argv`, else `LAGRANGE_MAX_CASES` or `AXONN_MAX_CASES`, else ExUnit's default."
    @spec max_cases(map(), [String.t()]) :: pos_integer()
    def max_cases(env \\ System.get_env(), argv \\ System.argv()) do
      {opts, _rest, _invalid} = OptionParser.parse(argv, strict: [max_cases: :integer])

      cond do
        opts[:max_cases] -> opts[:max_cases]
        value = env["LAGRANGE_MAX_CASES"] || env["AXONN_MAX_CASES"] -> String.to_integer(value)
        true -> System.schedulers_online() * 2
      end
    end
  end
end
