if Mix.env() == :test do
  defmodule Lagrange.Examples.Domain do
    @moduledoc """
    `use Lagrange.Examples.Domain, domain: D`: for every action of `D`'s resources
    that declares no `outcomes`, a companion test module,
    run side by side with the others, holding its generated base example and
    the examples derived from it (`verification/FR-059`). An action that declares
    `outcomes` is left to its written companions, which the suite loads from
    the project's `test/**/*_examples_test.exs` whether or not the run selected
    them, and the suite's `Unchecked` module fails on each declared outcome none
    covers. `resources:` limits
    the suite to those resources; `product:` names the product module its
    tenants and actors come from (`verification/FR-1233`); `skip:` maps
    `{resource, action}` to why its base is not run, or
    `{resource, action, example}` to why that one example is not, the
    action's other examples running, or `{resource, action, {:outcome, outcome}}`
    to why no example covers that declared outcome. `derive:` adds the
    refusals of `Lagrange.Examples.Refusals` (`:constraints`, `:identities`,
    `:read_back`, `verification/FR-1235`), and the `another_tenant_reference`
    examples of `Lagrange.Examples.References` (`:references`,
    `verification/FR-1588`), and the `without_argument` examples of
    `Lagrange.Examples.WithoutArgument` (`:without_argument`,
    `verification/FR-1589`), and `lock:` a path whose derived
    keys the suite's `derived keys hold the lock` test holds
    (`verification/FR-1236`). An action whose base cannot be built, or that
    the product's member is refused, is named in the run's summary with the
    reason, as is a constraint no value breaks; every base that runs must
    pass. The suite's `Unchecked` module fails the run naming each action whose
    base cannot be built and each declared outcome no example covers, unless a
    skip names it with a reason (`report-what-the-kit-could-not-check`). Under the `:precommit` gate only touched resources run
    (`verification/FR-1239`). Other options pass to `ExUnit.Case`; the suite
    is async unless told otherwise.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{
      Coverage,
      Derive,
      Gate,
      Generated,
      Info,
      References,
      Refusals,
      Runner,
      WithoutArgument
    }

    alias Lagrange.Resource.Verification

    @type entry :: {String.t(), String.t()}

    defmacro __using__(opts) do
      {domain, opts} = Keyword.pop!(opts, :domain)
      {resources, opts} = Keyword.pop(opts, :resources)
      {skip, opts} = Keyword.pop(opts, :skip, [])
      {product, opts} = Keyword.pop(opts, :product)
      {derive, opts} = Keyword.pop(opts, :derive, [])
      {lock, case_opts} = Keyword.pop(opts, :lock)
      product = product && Macro.expand(product, __CALLER__)
      Lagrange.Examples.Product.check!(product)
      domain = Macro.expand(domain, __CALLER__)
      resources = resources && Enum.map(resources, &Macro.expand(&1, __CALLER__))
      skip = Lagrange.Examples.Literal.value(skip, __CALLER__)
      case_opts = Keyword.put_new(case_opts, :async, true)
      outer = __CALLER__.module

      {suites, unbuildable, skipped} =
        plan(domain, outer, resources: resources, skip: skip, product: product, derive: derive)

      modules = for suite <- suites, do: companion(suite, outer, product, case_opts)
      covered = resources || Ash.Domain.Info.resources(domain)
      keys = for {_name, _subject, examples} <- suites, meta <- examples, do: meta.key

      lock_test =
        if lock do
          quote do
            defmodule unquote(Module.concat(outer, "Lock")) do
              use ExUnit.Case, async: true

              @tag subject: unquote(Info.key(domain) <> "/lock")
              @tag derived: unquote(inspect(domain))
              test "derived keys hold the lock" do
                Lagrange.Examples.Lock.assert!(unquote(lock), unquote(covered), unquote(keys))
              end
            end
          end
        end

      skip_keys = Enum.map(skip, &elem(&1, 0))
      unchecked = unchecked_test(domain, resources, outer, unbuildable, skip_keys, case_opts)

      quote do
        unquote_splicing(modules)
        unquote(lock_test)
        unquote(unchecked)

        @doc false
        def __lagrange_domain__, do: unquote(domain)

        @doc false
        def __lagrange_registered__, do: unquote(Keyword.get(case_opts, :register, true))

        @doc false
        def __lagrange_resources__, do: unquote(covered)

        @doc false
        def __lagrange_skip_keys__, do: unquote(Macro.escape(skip_keys))

        @doc false
        def __lagrange_unbuildable__, do: unquote(Macro.escape(unbuildable))

        @doc false
        def __lagrange_skipped__, do: unquote(Macro.escape(skipped))

        @doc false
        def __lagrange_suites__, do: unquote(Enum.map(suites, &elem(&1, 0)))

        @doc false
        def __lagrange_keys__, do: unquote(keys)
      end
    end

    @doc false
    @spec plan(module(), module(), keyword()) ::
            {[{module(), {module(), atom()}, [map()]}], [entry()], [entry()]}
    def plan(domain, module, opts \\ []) do
      skip = Map.new(Keyword.get(opts, :skip, []))
      only = Keyword.get(opts, :resources)
      product = Keyword.get(opts, :product)
      derive = Keyword.get(opts, :derive, [])

      results =
        for resource <- only || Ash.Domain.Info.resources(domain),
            %{name: name} <- Ash.Resource.Info.actions(resource) do
          subject = {resource, name}
          outcomes = skipped_outcomes!(subject, skip)

          case Map.fetch(skip, subject) do
            {:ok, reason} -> [{:skipped, {Info.key(subject), reason}} | outcomes]
            :error -> [planned(module, subject, product, derive, skip) | outcomes]
          end
        end
        |> List.flatten()

      {for({:suite, suite} <- results, do: suite),
       for({:unbuildable, entry} <- results, do: entry),
       for({:skipped, entry} <- results, do: entry)}
    end

    # An action that declares `outcomes` is its written companions' (a written companion takes
    # precedence, `verification/FR-059`): the suite builds no base for it, and its `Unchecked`
    # module fails on each declared outcome no companion covers.
    defp planned(module, {resource, action} = subject, product, derive, skip) do
      if written?(resource, action),
        do: [],
        else: generated(module, subject, product, derive, skip)
    end

    defp written?(resource, name) do
      Verification.Info.verified?(resource) and Verification.Info.outcomes(resource, name) != nil
    end

    defp generated(module, {resource, action} = subject, product, derive, skip) do
      case Derive.generated(subject, product) do
        {:ok, base, derived} ->
          {refusals, summary} = Refusals.derive(subject, base, derive)
          refused = for reason <- List.wrap(base[:refused]), do: {Info.key(subject), reason}
          summary = refused ++ Derive.unbound(subject, product) ++ summary

          refusals =
            refusals ++
              References.derive(subject, base, derive, product) ++
              WithoutArgument.derive(subject, base, derive, product)

          check_skipped!(subject, base, derived ++ refusals, skip)

          {kept, dropped} =
            Enum.split_with([base | derived] ++ refusals, fn meta ->
              not Map.has_key?(skip, {resource, action, meta.name})
            end)

          examples = for meta <- kept, do: Map.put(meta, :key, Info.key(subject, meta.name))

          dropped =
            for meta <- dropped,
                do:
                  {Info.key(subject, meta.name), Map.fetch!(skip, {resource, action, meta.name})}

          [{:suite, {companion_name(module, subject), subject, examples}}] ++
            for entry <- summary ++ dropped, do: {:skipped, entry}

        {kind, reason} ->
          [{kind, {Info.key(subject), reason}}]
      end
    end

    # A `{resource, action, {:outcome, outcome}}` key names an outcome the action declares: a key
    # naming none is a stale or mistyped skip. Each is a skipped row of the report.
    defp skipped_outcomes!({resource, action} = subject, skip) do
      for {{^resource, ^action, {:outcome, outcome}}, reason} <- skip do
        declared =
          (Verification.Info.verified?(resource) &&
             Verification.Info.outcomes(resource, action)) || []

        if outcome not in declared do
          raise ArgumentError,
                "skip: #{inspect({resource, action, {:outcome, outcome}})} names no declared " <>
                  "outcome of #{Info.key(subject)}; it declares #{inspect(declared)}"
        end

        {:skipped, {"#{Info.key(subject)} outcome #{inspect(outcome)}", reason}}
      end
    end

    # A `{resource, action, example}` key names one of the action's derived examples: a key
    # naming none is a stale or mistyped skip, and the base is skipped as `{resource, action}`.
    defp check_skipped!({resource, action} = subject, base, derived, skip) do
      names = Enum.map(derived, & &1.name)

      for {^resource, ^action, example} when is_atom(example) <- Map.keys(skip) do
        cond do
          example == base.name ->
            raise ArgumentError,
                  "skip: #{inspect({resource, action, example})} names the base example of " <>
                    "#{Info.key(subject)}; skip the whole action with " <>
                    inspect({resource, action})

          example not in names ->
            raise ArgumentError,
                  "skip: #{inspect({resource, action, example})} names no derived example of " <>
                    "#{Info.key(subject)}; its derived examples are #{inspect(names)}"

          true ->
            :ok
        end
      end
    end

    @doc """
    Runs example `name` of a domain suite's `companion`, unless the gate
    leaves its resource out: a derived example only once its generated base
    passed, whichever test ran it first, and failing as its base's error
    when the base failed (`verification/FR-9113`).
    """
    @spec run(module(), atom(), map()) :: :ok
    def run(companion, name, context) do
      {resource, _action} = Info.subject(companion)

      if Gate.selected?(resource) do
        case Info.example(companion, name) do
          %{run: module} ->
            :ok = Generated.ensure!(companion, name, context)
            module.run(companion, name, context)

          %{name: :generated} ->
            Runner.run(companion, :generated, context)

          _example ->
            :ok = Generated.ensure!(companion, name, context)
            Runner.run(companion, name, context)
        end
      else
        IO.puts("#{Info.key(resource)}: skipped under precommit, untouched")
      end
    end

    # The suite's `Unchecked` module (`report-what-the-kit-could-not-check`): one test that fails
    # naming each action whose base cannot be built and no skip names, one that fails naming each
    # declared outcome no example covers. Sync, so every companion of the run is loaded when it
    # looks; the outcome test reads them then. Tagged `derived:` with the domain, as `Lock` is, so
    # `--only derived` and the mount-on lane run them.
    defp unchecked_test(domain, resources, outer, unbuildable, skip_keys, case_opts) do
      key =
        if resources,
          do: "#{Info.key(domain)}/unchecked/#{inspect(outer)}",
          else: "#{Info.key(domain)}/unchecked"

      case_opts = [async: false] ++ Keyword.take(case_opts, [:register])
      resources = resources || Ash.Domain.Info.resources(domain)

      quote do
        defmodule unquote(Module.concat(outer, "Unchecked")) do
          use ExUnit.Case, unquote(case_opts)

          @tag subject: unquote(key <> "/built")
          @tag derived: unquote(inspect(domain))
          test "every action is built, or skipped with a reason" do
            Lagrange.Examples.Domain.assert_built!(unquote(Macro.escape(unbuildable)))
          end

          @tag subject: unquote(key <> "/outcomes")
          @tag derived: unquote(inspect(domain))
          test "every declared outcome is covered, or skipped with a reason" do
            Lagrange.Examples.Domain.assert_covered!(
              unquote(resources),
              unquote(Macro.escape(skip_keys))
            )
          end
        end
      end
    end

    @doc false
    @spec assert_built!([entry()]) :: :ok
    def assert_built!(unbuildable) do
      case Enum.uniq(unbuildable) do
        [] ->
          :ok

        rows ->
          raise ExUnit.AssertionError,
            message:
              "the kit cannot build these actions, and no skip names them:\n" <>
                Enum.map_join(rows, "\n", fn {key, reason} -> "  #{key}: #{reason}" end) <>
                "\ndeclare the action's outcomes and write a companion covering each, " <>
                "or skip `{resource, action}` with a reason"
      end
    end

    @doc false
    @spec assert_covered!([module()], [term()]) :: :ok
    def assert_covered!(resources, skip_keys) do
      missing = Coverage.uncovered_outcomes(resources, skip_keys)

      remaining =
        if missing != [] and Coverage.require_companions(missing) != [],
          do: Coverage.uncovered_outcomes(resources, skip_keys),
          else: missing

      case remaining do
        [] ->
          :ok

        rows ->
          raise ExUnit.AssertionError,
            message:
              "no example covers these declared outcomes, and no skip names them:\n" <>
                Enum.map_join(rows, "\n", fn {key, outcome} ->
                  "  #{key} #{inspect(outcome)}"
                end) <>
                "\nwrite an example expecting each, or skip " <>
                "`{resource, action, {:outcome, outcome}}` with a reason"
      end
    end

    defp companion_name(module, {resource, name}) do
      Module.concat([
        module,
        resource |> Module.split() |> Enum.join(),
        Macro.camelize("#{name}")
      ])
    end

    defp companion(
           {companion, {resource, action} = subject, [base | derived] = examples},
           outer,
           product,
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
            @tag derived: unquote(inspect(resource))
            test unquote(Atom.to_string(meta.name)), context do
              Lagrange.Examples.Domain.run(__MODULE__, unquote(meta.name), context)
            end
          end
        end

      quote do
        defmodule unquote(companion) do
          use ExUnit.Case, unquote(case_opts)

          setup tags do
            Lagrange.Examples.Product.sandbox(unquote(product), tags)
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
