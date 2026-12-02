if Mix.env() == :test do
  defmodule LagrangeWeb.Journey do
    use Boundary, deps: [Lagrange.TestKit.SignIn]

    @moduledoc """
    Journeys (`verification/FR-034`): a person's path through a page as
    `given` and `actor` (the state) and steps (`visit`, `fill`, `press`,
    `answer`, `expect`, `act`), each journey one test keyed
    `journey:<module>/<name>`. A failure names the journey and its step,
    counted from 1 over the steps. `smoke: true` tags a journey `:playwright`,
    runs its steps through the app's browser case and, in a file under
    `test/<app>/journeys/`, counts it against `smoke.ceiling`. A flow that
    needs `act` to drive the browser belongs in the browser tier, not there.
    Smoke journeys live in a module that says
    `use LagrangeWeb.Journey, browser: true`, and that module holds no other. Such
    a module carries a `slow:` reason (`testing/FR-014`): `smoke.ceiling`, not
    the `slow` row, bounds it. A smoke journey's timeout is 20 s a step,
    never under ExUnit's 60 s or the module's own `timeout` tag.

    `act :name` (or `act {Module, :name}`) calls that public function with the
    test context; in a smoke journey each act gets a browser session of its own,
    with `browser:` merged into the module's `browser_context_opts`. `scenario:`
    names the requirement an act grades.

    Every step says whether it needs a browser (`verification/FR-062`): `needs:
    :browser` or `needs: :live`, an `act`'s default being `:browser` and every
    other verb's `:live`. A step that drives a client hook names it with
    `hooks: ["LagrangeWeb.Shell.Canvas.Viewport"]` (the hook's key in the colocated
    manifest). An act that reads no page, or only what LiveView's test client
    renders, says `needs: :live` and runs without a browser session; a smoke
    journey holds at least one step that needs a browser, and every registered
    hook is named by one (`precommit`'s `journey_acts`). Any reason a person can
    state is a reason for `needs: :browser`.

        journey :the_workspace_survives, smoke: true do
          act {Registry, :has_interactions_to_check}, needs: :live
          act {Reload, :keeps_the_arrangement}, hooks: ["LagrangeWeb.Shell.Layout.ClientState"]
        end

        journey :design_frame, smoke: true do
          act :scripts_run_in_document_order, scenario: "studio/FR-045/S2"
          act :reads_at_the_narrowest, browser: [viewport: %{width: 375, height: 900}]
        end

        use LagrangeWeb.Journey

        journey :answers_review do
          given run: {Lagrange.Engine.Test.AskPipeline, "hello"}
          actor :member
          visit :run
          press :approve, copies: "2", tone: "plain"
          expect decided: :approve, hides: [part: :gate]
        end

    `actor role` signs the journey in through `sign_in_as: {Module, :function}`,
    from the `use` or `config :lagrange_test_kit_web, sign_in_as:`, called once
    with a conn and the role and answering `{conn, tenant}`. Every visit after it
    carries that session; in a browser, `browser_case` signs in to that tenant. A
    journey with no `actor` visits signed out.

    The app names what a journey reads in its test config, and a `use` may
    override any of it:

        config :lagrange_test_kit_web, LagrangeWeb.Journey,
          endpoint: MyAppWeb.Endpoint,
          case: MyAppWeb.ConnCase,
          browser_case: MyAppWeb.BrowserCase,
          gate_pane: MyAppWeb.GatePane,
          gate_path: "/workspace/test/gates",
          root: Path.expand("..", __DIR__)

    `press` takes a gate action's name, or on any page a CSS selector or `text:`,
    the text of the one button that reads it, and submits the form that holds
    the control with the values `fill` gave (a control in none is clicked).
    `expect shows:` and `hides:` take `text:` as well as a selector:

        journey :ends_the_other_session do
          actor :member
          visit "/members/sessions"
          press text: "End session"
          expect shows: [text: "1 session"]
        end

    A missing `endpoint:`, or the case module a journey runs in, is a
    `CompileError` naming it.
    """
    @moduledoc tier: :extension

    @journeys "test/*/journeys/**/*_test.exs"
    @state [:given, :actor]
    @steps [:visit, :fill, :press, :answer, :expect, :act]
    @smoke_slow "a smoke journey drives a whole flow in a browser; smoke.ceiling counts it"
    @smoke_step_ms 20_000
    @options [:endpoint, :case, :browser_case, :gate_pane, :gate_path, :root, :sign_in_as]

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
        import LagrangeWeb.Journey, only: [journey: 2, journey: 3]
        Module.register_attribute(__MODULE__, :journeys, accumulate: true)
        @before_compile LagrangeWeb.Journey
      end
    end

    @doc false
    @spec options(keyword()) :: keyword()
    def options(opts \\ []),
      do: Keyword.merge(Lagrange.Config.get_env(:lagrange_test_kit_web, __MODULE__, []), opts)

    defp need!(opts, key, what) do
      case opts[key] do
        nil ->
          raise CompileError,
            description:
              "use LagrangeWeb.Journey needs #{key}: (#{what}); pass it to `use` or set it in " <>
                "config :lagrange_test_kit_web, LagrangeWeb.Journey"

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
                "`use LagrangeWeb.Journey, browser: true`, and that module holds no other"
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
            LagrangeWeb.Journey.Runner.run(
              unquote(name),
              unquote(Macro.escape(steps)),
              Map.put(context, :journey_options, @journey_options)
            )
      end
    end

    defp statements({:__block__, _meta, exprs}), do: exprs
    defp statements(expr), do: [expr]

    defp step({verb, _meta, args}, name, caller) when verb in @state or verb in @steps do
      step = {verb, Enum.map(args || [], &literal(&1, caller))}
      check_placement!(step, name)
      step
    end

    defp step(other, name, _caller) do
      raise CompileError,
        description:
          "journey #{inspect(name)}: #{Macro.to_string(other)} is not one of " <>
            inspect(@state ++ @steps)
    end

    defp check_placement!({verb, args}, name) do
      case List.last(args) do
        opts when is_list(opts) and opts != [] ->
          if Keyword.keyword?(opts), do: check_meta!(verb, opts, name)

        _ ->
          :ok
      end
    end

    defp check_meta!(verb, opts, name) do
      case Keyword.fetch(opts, :needs) do
        {:ok, needs} when needs not in [:browser, :live] ->
          raise CompileError,
            description:
              "journey #{inspect(name)}: #{verb} needs: #{inspect(needs)} must be :browser or :live"

        _ ->
          :ok
      end

      case Keyword.fetch(opts, :hooks) do
        {:ok, hooks} when hooks != [] ->
          if !(is_list(hooks) and Enum.all?(hooks, &is_binary/1)),
            do:
              raise(CompileError,
                description:
                  "journey #{inspect(name)}: #{verb} hooks: must be a list of hook names, " <>
                    "for example [\"LagrangeWeb.Shell.Canvas.Viewport\"]"
              )

        _ ->
          :ok
      end
    end

    defp literal(ast, caller) do
      ast |> Macro.expand_literals(caller) |> Lagrange.Examples.Literal.value(caller)
    end

    @doc "`context` with a fresh browser session as its `conn`, as each smoke act gets one."
    @spec session(map(), keyword()) :: map()
    def session(context, browser \\ []),
      do: LagrangeWeb.Journey.Runner.session(context, browser: browser)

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
            is_atom(action),
            action not in Lagrange.Engine.Test.actions(pipeline),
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
