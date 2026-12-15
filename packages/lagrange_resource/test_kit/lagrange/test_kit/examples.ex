if Mix.env() == :test do
  defmodule Lagrange.Examples do
    @moduledoc """
    A companion: `use Lagrange.Examples, for: {Resource, :action}` and one
    `example` per path, each registered as a test named and tagged by its
    subject key (`verification/FR-001`, `verification/FR-002`). `examples`
    declares rows that differ only in data (`verification/FR-015`); a field
    `draw(generator)` runs its row as a property (`verification/FR-1246`). The
    action's declarations add derived examples (`verification/FR-013`,
    `verification/FR-014`) and, on a verified action, a property over
    generated input (`verification/FR-016`). Its properties draw through
    `inputs/1` and run through `exercise/1` (`verification/FR-008`). A
    row's `scope: [actor: kind, tenant: state]` stands in place of its
    `actor` (`testing/FR-1269`). An example on a flow may drive it with `steps` (`verification/FR-035`).

    `product:` names the product module its tenants and actors come from
    (`verification/FR-1233`). Other options pass to `ExUnit.Case`.
    """

    use Boundary, check: [in: false, out: false]
    @moduledoc tier: :extension

    alias Lagrange.Examples.{Derive, Draw, Given, Info, Properties, Verifiers}

    @fields [
      :given,
      :actor,
      :on,
      :input,
      :state,
      :outcome,
      :expect,
      :fakes,
      :at,
      :waited,
      :setup,
      :steps,
      :scope
    ]
    @literal [:actor, :outcome, :on]

    defmacro __using__(opts) do
      {subject, opts} = Keyword.pop!(opts, :for)
      {product, case_opts} = Keyword.pop(opts, :product)
      case_opts = Lagrange.Examples.Coverage.case_options(case_opts)
      subject = expand_subject(subject, __CALLER__)
      product = product && Macro.expand(product, __CALLER__)
      Lagrange.Examples.Product.check!(product)

      quote do
        @before_compile Lagrange.Examples
        use ExUnit.Case, unquote(case_opts)
        import ExUnitProperties, only: [property: 1, property: 2, property: 3, check: 1, check: 2]
        import Lagrange.Examples, only: [example: 2, examples: 2, inputs: 1, exercise: 1]
        import Lagrange.Examples.Draw, only: [decimal: 1]

        Module.register_attribute(__MODULE__, :lagrange_examples, accumulate: true)
        Module.register_attribute(__MODULE__, :lagrange_example_values, accumulate: true)
        @lagrange_examples_subject unquote(Macro.escape(subject))
        @lagrange_examples_line unquote(__CALLER__.line)
        @lagrange_examples_product unquote(product)

        setup tags do
          Lagrange.Examples.Product.sandbox(@lagrange_examples_product, tags)
          :ok
        end
      end
    end

    @doc "Declares one example of the companion's subject."
    defmacro example(name, do: block) when is_atom(name) do
      fields = fields(name, block, __CALLER__)
      register(name, fields, Keyword.delete(fields, :outcome), __CALLER__.line, __CALLER__)
    end

    @doc """
    Declares one example per row, `name, fields -> outcome` or
    `name -> outcome`, each row's fields over the shared `fields`; `given`
    merges by name.
    """
    defmacro examples(shared, do: rows) when is_list(shared) do
      Enum.map(rows, fn {:->, meta, [head, outcome]} ->
        {name, row} =
          case head do
            [name] -> {name, []}
            [name, row] when is_list(row) -> {name, row}
          end

        fields =
          shared
          |> Keyword.merge(row, fn
            :given, left, right -> Keyword.merge(left, right)
            _field, _left, right -> right
          end)
          |> Keyword.put(:outcome, outcome)

        for {field, _value} <- fields, field not in @fields do
          raise CompileError,
            file: __CALLER__.file,
            line: Keyword.get(meta, :line, __CALLER__.line),
            description:
              "example #{inspect(name)}: #{inspect(field)} is not one of #{inspect(@fields)}"
        end

        register(name, fields, row, Keyword.get(meta, :line, __CALLER__.line), __CALLER__)
      end)
    end

    defp register(name, fields, row, line, caller) do
      if Keyword.has_key?(fields, :steps) and Keyword.has_key?(fields, :on) do
        raise CompileError,
          file: caller.file,
          line: line,
          description: "example #{inspect(name)}: steps and on are exclusive"
      end

      {drawn, draws} = Draw.number(fields)

      meta = %{
        name: name,
        line: line,
        fields: Keyword.keys(fields),
        given: fields |> Keyword.get(:given, []) |> Keyword.keys(),
        states: states(fields, caller),
        actor: literal(fields, :actor, :member, caller),
        outcome: literal(fields, :outcome, :ok, caller),
        on: literal(fields, :on, nil, caller),
        setup?: Keyword.has_key?(fields, :setup),
        steps?: Keyword.has_key?(fields, :steps)
      }

      meta = if draws == 0, do: meta, else: Map.put(meta, :row, row)
      values = {:%{}, [], drawn}

      quote bind_quoted: [meta: Macro.escape(meta), values: Macro.escape(values)] do
        meta =
          Map.put(meta, :key, Lagrange.Examples.Info.key(@lagrange_examples_subject, meta.name))

        @lagrange_examples meta
        @lagrange_example_values {meta.name, values}

        test_name =
          ExUnit.Case.register_test(__MODULE__, __ENV__.file, meta.line, :test, meta.key,
            subject: meta.key
          )

        def unquote(test_name)(context),
          do: Lagrange.Examples.Runner.run(__MODULE__, unquote(meta.name), context)
      end
    end

    @doc "The generator `generator` with only the draws the subject's `requires` accepts."
    defmacro inputs(generator) do
      quote do: Lagrange.Examples.Properties.inputs(__MODULE__, unquote(generator))
    end

    @doc "Runs the subject on `input`, its checks asserted, and returns its classified result."
    defmacro exercise(input) do
      quote do: Lagrange.Examples.Properties.exercise(__MODULE__, unquote(input))
    end

    @doc """
    The built state an example runs on: `%{tenant:, scope:, actor:}` and each
    `given` record by name (`verification/FR-007`).
    """
    @spec build_given(module(), atom()) :: map()
    def build_given(companion, example), do: Given.build(companion, example)

    @doc false
    defmacro __before_compile__(env) do
      subject = Module.get_attribute(env.module, :lagrange_examples_subject)
      written = env.module |> Module.get_attribute(:lagrange_examples) |> Enum.reverse()
      values = Module.get_attribute(env.module, :lagrange_example_values)

      derived =
        for meta <- Derive.examples(subject, written, values, env),
            do: Map.put(meta, :key, Info.key(subject, meta.name))

      examples = written ++ derived
      Verifiers.Paths.verify!(subject, examples, env)

      tests =
        for meta <- derived do
          quote bind_quoted: [meta: Macro.escape(meta)] do
            test_name =
              ExUnit.Case.register_test(__MODULE__, __ENV__.file, meta.line, :test, meta.key,
                subject: meta.key
              )

            def unquote(test_name)(context),
              do: Lagrange.Examples.Runner.run(__MODULE__, unquote(meta.name), context)
          end
        end

      clauses =
        for {name, ast} <- values do
          quote do
            def __lagrange_example__(unquote(name)), do: unquote(ast)
          end
        end

      property = property(subject, Module.get_attribute(env.module, :lagrange_examples_line))

      derived_clauses =
        for meta <- derived do
          quote do
            def __lagrange_example__(unquote(meta.name)),
              do: Lagrange.Examples.Derive.values(__MODULE__, unquote(Macro.escape(meta)))
          end
        end

      quote do
        @doc false
        def __lagrange_product__, do: @lagrange_examples_product

        @doc false
        def __lagrange_examples__,
          do: %{
            subject: unquote(Macro.escape(subject)),
            examples: unquote(Macro.escape(examples))
          }

        unquote_splicing(tests)
        unquote(property)
        unquote_splicing(clauses)
        unquote_splicing(derived_clauses)

        def __lagrange_example__(name),
          do: raise(ArgumentError, "#{inspect(__MODULE__)} has no example #{inspect(name)}")
      end
    end

    defp property(subject, line) do
      if Properties.derives?(subject) do
        key = Info.key(subject, :any_input)

        quote bind_quoted: [key: key, line: line] do
          test_name =
            ExUnit.Case.register_test(__MODULE__, __ENV__.file, line, :property, key,
              property: true,
              subject: key
            )

          def unquote(test_name)(context),
            do: Lagrange.Examples.Properties.declared(__MODULE__, context)
        end
      end
    end

    defp expand_subject({module, name}, env) when is_atom(name),
      do: {Macro.expand(module, env), name}

    defp expand_subject(module, env), do: Macro.expand(module, env)

    defp fields(name, block, env) do
      block
      |> case do
        {:__block__, _, exprs} -> exprs
        expr -> [expr]
      end
      |> Enum.reduce([], fn
        {:given, _, [records]}, acc when is_list(records) ->
          Keyword.update(acc, :given, records, &(&1 ++ records))

        {field, _, [value]}, acc when field in @fields ->
          Keyword.put(acc, field, value)

        other, _acc ->
          raise CompileError,
            file: env.file,
            line: env.line,
            description:
              "example #{inspect(name)}: #{Macro.to_string(other)} is not one of " <>
                Enum.map_join(@fields, ", ", &inspect/1)
      end)
    end

    defp states(fields, env) do
      fields
      |> Keyword.get(:given, [])
      |> Enum.flat_map(fn
        {_name, state} when is_atom(state) ->
          [{nil, state}]

        {_name, {resource, state}} when is_atom(state) ->
          [{Macro.expand(resource, env), state}]

        {_name, {:{}, _, [resource, state, _attributes]}} when is_atom(state) ->
          [{Macro.expand(resource, env), state}]

        _record ->
          []
      end)
    end

    defp literal(fields, field, default, env) when field in @literal do
      case Keyword.fetch(fields, field) do
        :error -> default
        {:ok, ast} -> Lagrange.Examples.Literal.value(ast, env)
      end
    end
  end
end
