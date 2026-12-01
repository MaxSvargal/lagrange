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
  @compile {:no_warn_undefined, [@domain, @matrix, @laws, Lagrange.Examples.Product]}

  @doc """
  Mounts the suites. Options: `derived:` (false mounts none), `app:` (the app whose `ash_domains` config names the domains, default the Mix project app), `domains:` (instead of that config, or `[except: [domain]]` for that config less the ones named), `product:` (default
  `config :lagrange_test_kit, product:`), `matrix_skip:` (the `{resource, action}` pairs the access matrix leaves out, each with its reason in the config's comment), `domain_skip:` (the domain suite's `skip:`, each `{resource, action}` or `{resource, action, example}` with its reason), `derive:` (the refusals of `verification/FR-1235` the domain suite adds, default `[:constraints, :identities, :read_back]`) `lock:` (the path whose derived keys the domain suite holds, `verification/FR-1236`) and `files:` (the test files scanned for hand modules,
  default `test/**/*_test.exs`). Returns the mounted modules.
  """
  @spec mount!(keyword()) :: [module()]
  def mount!(opts \\ []) do
    if Keyword.get(opts, :derived, true) == false do
      []
    else
      domains = domains(opts)
      product = Keyword.get_lazy(opts, :product, &product/0)
      files = Keyword.get_lazy(opts, :files, fn -> Path.wildcard("test/**/*_test.exs") end)
      hand = hand_modules(files)
      derive = Keyword.get(opts, :derive, [:constraints, :identities, :read_back])
      skip = {Keyword.get(opts, :matrix_skip, []), Keyword.get(opts, :domain_skip, [])}
      lock = Keyword.get(opts, :lock)

      for domain <- domains,
          suite <- suites(),
          mounted?(suite),
          {:mount, only} <- [uncovered(suite, domain, hand)],
          name = mount(suite, domain, product, derive, skip, lock, only),
          do: name
    end
  end

  defp suites, do: [@domain, @matrix, @laws]
  defp mounted?(suite), do: Code.ensure_loaded?(suite)

  # `domains:` is the list to mount, or `[except: [domain]]` for the app's domains less those named
  # (`testing/FR-1636`; the config's `reason:` says why).
  defp domains(opts) do
    case Keyword.get(opts, :domains) do
      nil -> app_domains(opts)
      [except: dropped] -> app_domains(opts) -- List.wrap(dropped)
      list -> list
    end
  end

  defp app_domains(opts) do
    case opts[:app] || Mix.Project.config()[:app] do
      nil -> []
      app -> Application.get_env(app, :ash_domains, [])
    end
  end

  defp product, do: Application.get_env(:lagrange_test_kit, :product)

  defp mount(suite, domain, product, derive, {matrix_skip, domain_skip}, lock, only) do
    name = Module.concat([LagrangeTestKit.Mounted, inspect(suite), domain])
    options = if product, do: [domain: domain, product: product], else: [domain: domain]
    options = if suite == @laws, do: [domains: [domain]], else: options
    options = if only, do: options ++ [resources: only], else: options
    options = if suite == @domain, do: options ++ [derive: derive], else: options
    options = if suite == @domain and lock, do: options ++ [lock: lock], else: options

    options =
      if suite == @matrix and matrix_skip != [], do: options ++ [skip: matrix_skip], else: options

    # Escaped: a `{resource, action, example}` key is not a literal the `use` can carry.
    options =
      if suite == @domain and domain_skip != [],
        do: options ++ [skip: Macro.escape(domain_skip)],
        else: options

    if suite == @laws and not laws?(domain) do
      nil
    else
      body =
        quote do
          defmodule unquote(name) do
            unquote(case_use(suite, product))
            use unquote(suite), unquote(options)
          end
        end

      Code.eval_quoted(body, [], file: "mounted", line: 1)
      name
    end
  end

  # The matrix puts its tests into the module that `use`s it, so the module checks the test's
  # database out through the product as a domain suite's companion does; the others make their own
  # modules.
  defp case_use(@matrix, product) do
    quote do
      use ExUnit.Case, async: true

      setup tags do
        Lagrange.Examples.Product.sandbox(unquote(product), tags)
        :ok
      end
    end
  end

  defp case_use(_suite, _product), do: nil

  # What of `domain` a hand module of `suite` leaves to the mount (`testing/FR-1621`): the whole
  # domain when none covers it, nothing when one covers all of it (no `resources:`), else the
  # resources no hand module names.
  defp uncovered(suite, domain, hand) do
    covers = for {^suite, ^domain, resources} <- hand, do: resources

    cond do
      covers == [] ->
        {:mount, nil}

      Enum.any?(covers, &(&1 == :all)) or suite == @laws ->
        :covered

      true ->
        case Ash.Domain.Info.resources(domain) -- List.flatten(covers) do
          [] -> :covered
          rest -> {:mount, rest}
        end
    end
  end

  defp laws?(domain), do: Enum.any?(@laws.plan([domain]), &Map.has_key?(&1, :kit))

  # The `{suite, domain, resources}` triples a test file `use`s (`:all` with no `resources:`):
  # found in its AST, so no test file is compiled (the files compile after the helper ran).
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
      mod when mod in [@domain, @matrix] ->
        for d <- domain_refs(opts[:domain]), do: {mod, d, resource_refs(opts[:resources])}

      @laws ->
        for d <- domain_refs(opts[:domains]), do: {@laws, d, :all}

      _ ->
        []
    end
  end

  defp resource_refs(nil), do: :all
  defp resource_refs(list) when is_list(list), do: Enum.flat_map(list, &domain_refs/1)
  defp resource_refs(_other), do: :all

  defp domain_refs(nil), do: []
  defp domain_refs(list) when is_list(list), do: Enum.flat_map(list, &domain_refs/1)
  defp domain_refs(ast), do: List.wrap(module(ast))

  defp module({:__aliases__, _, parts}) when is_list(parts), do: Module.concat(parts)
  defp module(atom) when is_atom(atom), do: atom
  defp module(_), do: nil
end
