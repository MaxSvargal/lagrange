if Mix.env() == :test do
  defmodule Lagrange.Examples.Domain do
    @moduledoc """
    `use Lagrange.Examples.Domain, domain: D`: for every action of `D`'s resources
    that no companion's declared outcomes cover, a companion test module,
    run side by side with the others, holding its generated base example and
    the examples derived from it (`verification/FR-059`). `resources:` limits
    the suite to those resources; `skip:` maps `{resource, action}` to why its
    base is not run. An action whose base cannot be built, or that a member is
    refused, is named in the run's summary with the reason; every base that
    runs must pass. Other options pass to `ExUnit.Case`; the suite is async
    unless told otherwise. `product:` names the product module of the suite
    (`verification/FR-1233`) over the configured one. `matrix: true` adds a
    test per access matrix cell of each action, tagged `:matrix`, pinned in
    `access.matrix` (`verification/FR-1234`); `matrix:` also takes a file
    path or `[file:, expected:, written:]` (`Lagrange.Examples.Matrix`). `constraints: true` derives each accepted
    field's constraint refusals, each identity's duplicate and each write's
    read-back (`verification/FR-1235`, `Lagrange.Examples.Constraints`), and
    names what it cannot break in the summary. `references: true` derives each
    create's and update's `another_tenant_reference` examples
    (`verification/FR-1588`, `Lagrange.Examples.References`). `lock: true` (or a path) holds the
    derived keys against `derived.lock` (`verification/FR-1236`,
    `Lagrange.Examples.Lock`) in one more test, `derived keys hold the lock`.
    `gate:` names the gate over the environment's (`Lagrange.Examples.Gate`):
    under `:precommit` only the resources a diff touches run, the others
    named in the summary (`verification/FR-1239`).
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Constraints, Derive, Gate, Info, Product, Runner}
    alias Lagrange.Resource.Verification

    @type entry :: {String.t(), String.t()}

    defmacro __using__(opts) do
      {domain, opts} = Keyword.pop!(opts, :domain)
      {resources, opts} = Keyword.pop(opts, :resources)
      {skip, opts} = Keyword.pop(opts, :skip, [])
      {product, opts} = Keyword.pop(opts, :product)
      {constraints?, opts} = Keyword.pop(opts, :constraints, false)
      {references?, opts} = Keyword.pop(opts, :references, false)
      {lock, opts} = Keyword.pop(opts, :lock)
      {gate, opts} = Keyword.pop(opts, :gate)
      {matrix, case_opts} = Keyword.pop(opts, :matrix, false)
      domain = Macro.expand(domain, __CALLER__)
      product = if product, do: Macro.expand(product, __CALLER__), else: Product.impl()
      resources = resources && Enum.map(resources, &Macro.expand(&1, __CALLER__))
      skip = Lagrange.Examples.Literal.value(skip, __CALLER__)

      gate = Lagrange.Examples.Literal.value(gate, __CALLER__)

      matrix =
        Lagrange.Examples.Matrix.options(Lagrange.Examples.Literal.value(matrix, __CALLER__))

      matrix = if matrix && gate, do: Keyword.put(matrix, :gate, gate), else: matrix

      case_opts = Keyword.put_new(case_opts, :async, true)
      outer = __CALLER__.module

      {suites, unbuildable, skipped} =
        plan(domain, outer,
          resources: resources,
          skip: skip,
          product: product,
          constraints: constraints?,
          references: references?,
          gate: gate
        )

      modules = for suite <- suites, do: companion(suite, outer, {product, matrix}, case_opts)

      keys = for {_companion, _subject, examples} <- suites, meta <- examples, do: meta.key

      lock_test =
        lock_test(
          Lagrange.Examples.Lock.path(Lagrange.Examples.Literal.value(lock, __CALLER__)),
          outer,
          domain,
          resources,
          keys,
          case_opts
        )

      quote do
        unquote_splicing(modules)
        unquote(lock_test)

        @doc false
        def __lagrange_keys__, do: unquote(keys)

        @doc false
        def __lagrange_unbuildable__, do: unquote(Macro.escape(unbuildable))

        @doc false
        def __lagrange_skipped__, do: unquote(Macro.escape(skipped))

        @doc false
        def __lagrange_suites__, do: unquote(Enum.map(suites, &elem(&1, 0)))
      end
    end

    @doc false
    @spec plan(module(), module(), keyword()) ::
            {[{module(), {module(), atom()}, [map()]}], [entry()], [entry()]}
    def plan(domain, module, opts \\ []) do
      skip = Map.new(Keyword.get(opts, :skip, []))
      only = Keyword.get(opts, :resources)
      product = Keyword.get_lazy(opts, :product, &Product.impl/0)
      constraints? = Keyword.get(opts, :constraints, false)
      references? = Keyword.get(opts, :references, false)
      gate = Keyword.take(opts, [:gate, :touched])

      results =
        for resource <- Ash.Domain.Info.resources(domain),
            is_nil(only) or resource in only,
            selected? <- [Gate.selected?(resource, gate)],
            %{name: name} <- Ash.Resource.Info.actions(resource),
            not written?(resource, name) do
          subject = {resource, name}

          case {selected?, Map.fetch(skip, subject)} do
            {false, _skip} -> {:skipped, {Info.key(subject), "untouched under precommit"}}
            {true, {:ok, reason}} -> {:skipped, {Info.key(subject), reason}}
            {true, :error} -> generated(module, subject, product, constraints?, references?)
          end
        end

      {for({:suite, suite, _skipped} <- results, do: suite),
       for({:unbuildable, entry} <- results, do: entry),
       for({:skipped, entry} <- results, do: entry) ++
         for({:suite, _suite, skipped} <- results, entry <- skipped, do: entry)}
    end

    defp generated(module, subject, product, constraints?, references?) do
      case Derive.generated(subject, product, constraints: constraints?, references: references?) do
        {:ok, base, derived} ->
          examples =
            for meta <- [base | derived], do: Map.put(meta, :key, Info.key(subject, meta.name))

          skipped = if constraints?, do: Constraints.skipped(subject), else: []
          {:suite, {companion_name(module, subject), subject, examples}, skipped}

        {kind, reason} ->
          {kind, {Info.key(subject), reason}}
      end
    end

    @doc """
    Runs example `name` of a domain suite's `companion`: its generated base
    first, then the example.
    """
    @spec run(module(), atom(), map()) :: :ok
    def run(companion, name, context) do
      :ok = Runner.run(companion, :generated, context)
      if name == :generated, do: :ok, else: Runner.run(companion, name, context)
    end

    defp lock_test(nil, _outer, _domain, _resources, _keys, _case_opts), do: nil

    defp lock_test(path, outer, domain, resources, keys, case_opts) do
      owned = owned(domain, resources)

      quote do
        defmodule unquote(Module.concat(outer, "DerivedLock")) do
          use ExUnit.Case, unquote(case_opts)

          @tag subject: unquote(Info.key(domain) <> "/lock")
          test "derived keys hold the lock" do
            Lagrange.Examples.Lock.assert!(unquote(path), unquote(owned), unquote(keys))
          end
        end
      end
    end

    @doc "The subject prefixes (`Resource.action/`) whose derived keys a suite over `domain` answers for."
    @spec owned(module(), [module()] | nil) :: [String.t()]
    def owned(domain, only \\ nil) do
      for resource <- Ash.Domain.Info.resources(domain),
          is_nil(only) or resource in only,
          %{name: name} <- Ash.Resource.Info.actions(resource),
          not written?(resource, name),
          do: Info.key({resource, name}) <> "/"
    end

    defp written?(resource, name) do
      Verification.Info.verified?(resource) and Verification.Info.outcomes(resource, name) != nil
    end

    defp companion_name(module, {resource, name}) do
      Module.concat([
        module,
        resource |> Module.split() |> Enum.join(),
        Macro.camelize("#{name}")
      ])
    end

    defp cells(_subject, _product, nil), do: []

    defp cells(subject, product, opts) do
      for {{_resource, _action, kind, state} = cell, source} <-
            Lagrange.Examples.Matrix.plan(subject, product, opts) do
        quote do
          @tag :matrix
          test unquote("matrix #{kind} #{state}") do
            Lagrange.Examples.Matrix.run(
              unquote(Macro.escape(cell)),
              unquote(Macro.escape(source)),
              unquote(product),
              unquote(Macro.escape(opts))
            )
          end
        end
      end
    end

    defp companion(
           {companion, {resource, action} = subject, [base | derived] = examples},
           outer,
           {product, matrix},
           case_opts
         ) do
      clauses =
        for meta <- derived do
          quote do
            def __lagrange_example__(unquote(meta.name)),
              do: Lagrange.Examples.Derive.values(__MODULE__, unquote(Macro.escape(meta)))
          end
        end

      tests =
        for meta <- examples do
          quote do
            @tag subject: unquote(meta.key)
            test unquote(Atom.to_string(meta.name)), context do
              Lagrange.Examples.Domain.run(__MODULE__, unquote(meta.name), context)
            end
          end
        end ++ cells(subject, product, matrix)

      quote do
        defmodule unquote(companion) do
          use ExUnit.Case, unquote(case_opts)

          setup tags do
            Lagrange.Examples.Product.sandbox(Lagrange.Examples.Product.impl(__MODULE__), tags)
            :ok
          end

          @doc false
          def __lagrange_domain_suite__, do: unquote(outer)

          @doc false
          def __lagrange_product__, do: unquote(product)

          @doc false
          def __lagrange_examples__,
            do: %{
              subject: unquote(Macro.escape(subject)),
              examples: unquote(Macro.escape(examples))
            }

          @doc false
          def __lagrange_example__(unquote(base.name)),
            do: Lagrange.Examples.Generated.values(unquote(resource), unquote(action))

          unquote_splicing(clauses)

          describe unquote(Info.key(subject)) do
            (unquote_splicing(tests))
          end
        end
      end
    end
  end
end
