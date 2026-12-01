defmodule LagrangeTestKit.Mounted do
  @moduledoc """
  The derived suites of a product, mounted by `LagrangeTestKit.start/0` (`testing/FR-1621`).

  After ExUnit starts and before it runs, `mount!/1` compiles one test module per domain of the
  product app's `ash_domains` config and per derived suite: `Lagrange.Examples.Domain`,
  `Lagrange.Examples.Matrix` and `LagrangeTestKit.Laws` (the last only when a kit's law covers a
  resource of the domain). The product module is `config :lagrange_test_kit, product:`, else the
  platform default. A suite a test file already `use`s over the same domain is not mounted, so
  a hand file and the mounted one never both run. `derived: false` mounts none.

  The derived suites live in `lagrange_resource`, which depends on this package, so they are
  called by name and only when loaded.
  """
  @moduledoc tier: :internal

  @domain Lagrange.Examples.Domain
  @matrix Lagrange.Examples.Matrix
  @laws LagrangeTestKit.Laws
  @compile {:no_warn_undefined, [@domain, @matrix, @laws]}

  @doc """
  Mounts the suites. Options: `derived:` (false mounts none), `app:` (the app whose `ash_domains` config names the domains, default the Mix project app), `domains:` (instead of that config), `product:` (default
  `config :lagrange_test_kit, product:`), `derive:` (the refusals of `verification/FR-1235` the domain suite adds, default `[:constraints, :identities, :read_back]`) and `files:` (the test files scanned for hand modules,
  default `test/**/*_test.exs`). Returns the mounted modules.
  """
  @spec mount!(keyword()) :: [module()]
  def mount!(opts \\ []) do
    if Keyword.get(opts, :derived, true) == false do
      []
    else
      domains = Keyword.get_lazy(opts, :domains, fn -> app_domains(opts) end)
      product = Keyword.get_lazy(opts, :product, &product/0)
      files = Keyword.get_lazy(opts, :files, fn -> Path.wildcard("test/**/*_test.exs") end)
      hand = hand_modules(files)
      derive = Keyword.get(opts, :derive, [:constraints, :identities, :read_back])

      for domain <- domains,
          suite <- suites(),
          {suite, domain} not in hand,
          mounted?(suite),
          name = mount(suite, domain, product, derive),
          do: name
    end
  end

  defp suites, do: [@domain, @matrix, @laws]
  defp mounted?(suite), do: Code.ensure_loaded?(suite)

  defp app_domains(opts) do
    case opts[:app] || Mix.Project.config()[:app] do
      nil -> []
      app -> Application.get_env(app, :ash_domains, [])
    end
  end

  defp product, do: Application.get_env(:lagrange_test_kit, :product)

  defp mount(suite, domain, product, derive) do
    name = Module.concat([LagrangeTestKit.Mounted, inspect(suite), domain])
    options = if product, do: [domain: domain, product: product], else: [domain: domain]
    options = if suite == @laws, do: [domains: [domain]], else: options
    options = if suite == @domain, do: options ++ [derive: derive], else: options

    if suite == @laws and not laws?(domain) do
      nil
    else
      body =
        quote do
          defmodule unquote(name) do
            unquote(case_use(suite))
            use unquote(suite), unquote(options)
          end
        end

      Code.eval_quoted(body, [], file: "mounted", line: 1)
      name
    end
  end

  # The matrix puts its tests into the module that `use`s it; the others make their own modules.
  defp case_use(@matrix), do: quote(do: use(ExUnit.Case, async: true))
  defp case_use(_), do: nil

  defp laws?(domain), do: Enum.any?(@laws.plan([domain]), &Map.has_key?(&1, :kit))

  # The `{suite, domain}` pairs a test file `use`s: found in its AST, so no test file is compiled
  # (the files compile after the helper ran).
  defp hand_modules(files) do
    for file <- files,
        {:ok, ast} <- [Code.string_to_quoted(File.read!(file))],
        pair <- uses(ast),
        do: pair
  end

  defp uses(ast) do
    {_, found} =
      Macro.prewalk(ast, [], fn
        {:use, _, [suite, opts]} = node, acc when is_list(opts) ->
          {node, acc ++ pairs(suite, opts)}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp pairs(suite, opts) do
    case module(suite) do
      mod when mod in [@domain, @matrix] -> for d <- domain_refs(opts[:domain]), do: {mod, d}
      @laws -> for d <- domain_refs(opts[:domains]), do: {@laws, d}
      _ -> []
    end
  end

  defp domain_refs(nil), do: []
  defp domain_refs(list) when is_list(list), do: Enum.flat_map(list, &domain_refs/1)
  defp domain_refs(ast), do: List.wrap(module(ast))

  defp module({:__aliases__, _, parts}) when is_list(parts), do: Module.concat(parts)
  defp module(atom) when is_atom(atom), do: atom
  defp module(_), do: nil
end
