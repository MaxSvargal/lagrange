if Mix.env() == :test do
  defmodule AxonnWeb.Journey do
    @moduledoc """
    Journeys (`verification/FR-034`): a person's path through a page as
    `given` and `actor` (the state) and steps (`visit`, `fill`, `press`,
    `answer`, `expect`, `act`), each journey one test keyed
    `journey:<module>/<name>`. A failure names the journey and its step,
    counted from 1 over the steps. `smoke: true` tags a journey `:playwright`,
    runs its steps through the app's browser case and, in a file under
    `test/axonn_web/journeys/`, counts it against `smoke.ceiling`. A flow that
    needs `act` to drive the browser belongs in the browser tier, not there.
    Smoke journeys live in a module that says
    `use AxonnWeb.Journey, browser: true`, and that module holds no other. Such
    a module carries a `slow:` reason (`testing/FR-014`): `smoke.ceiling`, not
    the `slow` row, bounds it. A smoke journey's timeout is 20 s a step,
    never under ExUnit's 60 s or the module's own `timeout` tag.

    `act :name` (or `act {Module, :name}`) calls that public function with the
    test context; in a smoke journey each act gets a browser session of its own,
    with `browser:` merged into the module's `browser_context_opts`. `scenario:`
    names the requirement an act grades.

        journey :design_frame, smoke: true do
          act :scripts_run_in_document_order, scenario: "studio/FR-045/S2"
          act :reads_at_the_narrowest, browser: [viewport: %{width: 375, height: 900}]
        end

        use AxonnWeb.Journey

        journey :answers_review do
          given run: {Axonn.Engine.Test.AskPipeline, "hello"}
          actor :member
          visit :run
          press :approve, copies: "2", tone: "plain"
          expect decided: :approve, hides: [part: :gate]
        end

    The app names what a journey reads in its test config, and a `use` may
    override any of it:

        config :axonn_test_kit_web, AxonnWeb.Journey,
          endpoint: MyAppWeb.Endpoint,
          case: MyAppWeb.ConnCase,
          browser_case: MyAppWeb.BrowserCase,
          gate_pane: MyAppWeb.GatePane,
          gate_path: "/workspace/test/gates",
          root: Path.expand("../apps/my_app_web", __DIR__)

    A missing `endpoint:`, or the case module a journey runs in, is a
    `CompileError` naming it.
    """

    @journeys "test/axonn_web/journeys/**/*_test.exs"
    @state [:given, :actor]
    @steps [:visit, :fill, :press, :answer, :expect, :act]
    @smoke_slow "a smoke journey drives a whole flow in a browser; smoke.ceiling counts it"
    @smoke_step_ms 20_000
    @options [:endpoint, :case, :browser_case, :gate_pane, :gate_path, :root]

    defmacro __using__(opts) do
      opts = options(opts)
      register? = Keyword.get(opts, :register, true)
      browser? = Keyword.get(opts, :browser, false)
      need!(opts, :endpoint, "the Phoenix endpoint a journey visits")

      case_template =
        if browser? do
          browser_case = need!(opts, :browser_case, "the case module a smoke journey runs in")

          case_opts =
            [async: Keyword.get(opts, :async, false), register: register?] ++
              Keyword.drop(opts, [:browser, :async, :register | @options])

          quote do
            use unquote(browser_case), unquote(case_opts)
            @moduletag slow: unquote(@smoke_slow)
          end
        else
          conn_case = need!(opts, :case, "the case module a journey runs in")

          quote do
            use unquote(conn_case),
              async: unquote(Keyword.get(opts, :async, true)),
              register: unquote(register?)
          end
        end

      quote do
        unquote(case_template)
        Module.put_attribute(__MODULE__, :journey_browser, unquote(browser?))
        Module.put_attribute(__MODULE__, :journey_options, unquote(Keyword.take(opts, @options)))
        import AxonnWeb.Journey, only: [journey: 2, journey: 3]
        Module.register_attribute(__MODULE__, :journeys, accumulate: true)
        @before_compile AxonnWeb.Journey
      end
    end

    @doc false
    @spec options(keyword()) :: keyword()
    def options(opts \\ []),
      do: Keyword.merge(Axonn.Config.get_env(:axonn_test_kit_web, __MODULE__, []), opts)

    defp need!(opts, key, what) do
      case opts[key] do
        nil ->
          raise CompileError,
            description:
              "use AxonnWeb.Journey needs #{key}: (#{what}); pass it to `use` or set it in " <>
                "config :axonn_test_kit_web, AxonnWeb.Journey"

        value ->
          value
      end
    end

    defmacro __before_compile__(_env) do
      quote do
        @doc false
        def __journeys__, do: Enum.reverse(@journeys)
      end
    end

    @doc "Declares the journey `name`; `smoke: true` runs it in the browser tier."
    defmacro journey(name, opts \\ [], do: block) do
      steps =
        block
        |> statements()
        |> Enum.map(&step(&1, name, __CALLER__))

      smoke? = Keyword.get(opts, :smoke, false)
      timeout = max(60_000, @smoke_step_ms * length(steps))

      quote bind_quoted: [
              name: name,
              smoke?: smoke?,
              timeout: timeout,
              steps: Macro.escape(steps)
            ] do
        if smoke? != Module.get_attribute(__MODULE__, :journey_browser, false) do
          raise CompileError,
            description:
              "journey #{inspect(name)}: smoke journeys live in a module that says " <>
                "`use AxonnWeb.Journey, browser: true`, and that module holds no other"
        end

        @journeys {name, steps}
        key = "journey:#{inspect(__MODULE__)}/#{name}"

        timeout =
          Enum.max([
            timeout
            | for(
                tags when is_list(tags) <- Module.get_attribute(__MODULE__, :moduletag, []),
                {:timeout, declared} <- tags,
                do: declared
              )
          ])

        tags =
          if smoke?,
            do: [subject: key, playwright: true, smoke: true, timeout: timeout],
            else: [subject: key]

        test_name =
          ExUnit.Case.register_test(__MODULE__, __ENV__.file, __ENV__.line, :test, key, tags)

        def unquote(test_name)(context),
          do:
            AxonnWeb.Journey.Runner.run(
              unquote(name),
              unquote(Macro.escape(steps)),
              Map.put(context, :journey_options, @journey_options)
            )
      end
    end

    defp statements({:__block__, _meta, exprs}), do: exprs
    defp statements(expr), do: [expr]

    defp step({verb, _meta, args}, _name, caller) when verb in @state or verb in @steps do
      {verb, Enum.map(args || [], &literal(&1, caller))}
    end

    defp step(other, name, _caller) do
      raise CompileError,
        description:
          "journey #{inspect(name)}: #{Macro.to_string(other)} is not one of " <>
            inspect(@state ++ @steps)
    end

    defp literal(ast, caller) do
      ast |> Macro.expand_literals(caller) |> Axonn.Examples.Literal.value(caller)
    end

    @doc "`context` with a fresh browser session as its `conn`, as each smoke act gets one."
    @spec session(map(), keyword()) :: map()
    def session(context, browser \\ []),
      do: AxonnWeb.Journey.Runner.session(context, browser: browser)

    @doc "Merges `tags` into an act's `context` and runs `setups` over it as ExUnit runs `setup`."
    @spec prepare(map(), map(), [(map() -> term())]) :: map()
    def prepare(context, tags, setups) do
      Enum.reduce(setups, Map.merge(context, tags), fn setup, acc ->
        case setup.(acc) do
          :ok -> acc
          {:ok, more} -> Map.merge(acc, Map.new(more))
          more when is_map(more) or is_list(more) -> Map.merge(acc, Map.new(more))
        end
      end)
    end

    @doc """
    The presses in `module`'s journeys of an action no declaration reachable
    from the journey's `given run:` pipeline has, each naming the journey and
    the action.
    """
    @spec lint(module()) :: :ok | {:error, [String.t()]}
    def lint(module) do
      findings =
        for {name, steps} <- module.__journeys__(),
            pipeline = pipeline(steps),
            pipeline != nil,
            {verb, [action | _]} <- steps,
            verb in [:press, :answer],
            action not in Axonn.Engine.Test.actions(pipeline),
            do:
              "journey #{inspect(name)}: #{verb} #{inspect(action)}: no gate " <>
                "reachable from #{inspect(pipeline)} declares it"

      if findings == [], do: :ok, else: {:error, findings}
    end

    defp pipeline(steps) do
      Enum.find_value(steps, fn
        {:given, [opts]} -> with {pipeline, _input} <- opts[:run], do: pipeline
        _step -> nil
      end)
    end

    @doc """
    Every smoke journey, `{module, test_name}`, read from the source of each
    journey file under `#{@journeys}`.
    """
    @spec smoke() :: [{module(), atom()}]
    def smoke do
      for file <- files(),
          {module, name} <- declared(file),
          do: {module, :"test journey:#{inspect(module)}/#{name}"}
    end

    @doc "Every journey file under `#{@journeys}`."
    @spec files() :: [Path.t()]
    def files, do: Path.wildcard(Path.join(root(), @journeys))

    @doc false
    @spec ceiling() :: non_neg_integer()
    def ceiling do
      {ceiling, ""} =
        root()
        |> Path.join("smoke.ceiling")
        |> File.read!()
        |> String.split("#", parts: 2)
        |> hd()
        |> String.trim()
        |> Integer.parse()

      ceiling
    end

    @doc "`:ok`, or the error when the smoke journeys outnumber the ceiling."
    @spec ratchet() :: :ok | {:error, String.t()}
    def ratchet do
      count = length(smoke())

      if count <= ceiling(),
        do: :ok,
        else: {:error, "#{count} smoke journeys, over the smoke.ceiling of #{ceiling()}"}
    end

    defp root, do: Keyword.fetch!(options(), :root)

    defp declared(file) do
      {_, found} =
        file
        |> File.read!()
        |> Code.string_to_quoted!()
        |> Macro.prewalk([], fn
          {:defmodule, _, [{:__aliases__, _, parts}, [do: body]]} = node, acc ->
            {node, acc ++ for(name <- smoke_names(body), do: {Module.concat(parts), name})}

          node, acc ->
            {node, acc}
        end)

      Enum.uniq(found)
    end

    defp smoke_names(body) do
      {_, names} =
        Macro.prewalk(body, [], fn
          {:journey, _, [name, opts | _]} = node, acc when is_atom(name) and is_list(opts) ->
            {node, if(Keyword.get(opts, :smoke) == true, do: [name | acc], else: acc)}

          node, acc ->
            {node, acc}
        end)

      Enum.reverse(names)
    end
  end
end
