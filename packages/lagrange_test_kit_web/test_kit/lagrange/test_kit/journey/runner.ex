if Mix.env() == :test do
  defmodule LagrangeWeb.Journey.Runner do
    @moduledoc """
    Runs a journey's steps (`verification/FR-034`) through `Phoenix.LiveViewTest`,
    or a smoke journey's through the browser case session it is given:
    `given run:` parks a run of the pipeline in a fresh tenant, `visit :run`
    draws its open gate, and a failure raises naming the journey and the
    step's ordinal. Each smoke act gets its own browser session, closed when
    the act ends.

    A smoke journey is placed by what each step needs (`verification/FR-062`).
    An `act` needs a browser unless it says `needs: :live`; the other steps
    need none unless one says `needs: :browser`. Consecutive steps that are not
    acts run as one script, in a browser when any of them needs one, and every
    act is a run of its own. A run that needs no browser goes through
    LiveView's test client and opens no browser session.
    """
    @moduledoc tier: :public
    import Phoenix.LiveViewTest

    require Logger

    alias Lagrange.TestKit.SignIn
    alias LagrangeWeb.Journey.Control
    alias LagrangeWeb.Journey.RunHost

    @sessions {__MODULE__, :sessions}

    @meta [:needs, :hooks]

    @doc false
    def run(name, steps, context) do
      state = %{
        name: name,
        conn: context[:conn] || Phoenix.ConnTest.build_conn(),
        browser_conn: context[:conn],
        browser?: false,
        smoke?: context[:smoke] == true,
        options: context[:journey_options] || LagrangeWeb.Journey.options(),
        context: context,
        fills: %{}
      }

      steps
      |> placed()
      |> Enum.reduce({state, 0}, fn
        {:state, verb, args}, {state, ordinal} ->
          {apply_state(verb, args, state), ordinal}

        {:run, needs, run}, {state, ordinal} ->
          {done, ordinal} =
            Enum.reduce(run, {run_state(state, needs), ordinal}, fn {verb, args},
                                                                    {state, ordinal} ->
              ordinal = ordinal + 1
              {act(verb, args, Map.put(state, :at, {ordinal, verb, args})), ordinal}
            end)

          {settle(done, state), ordinal}
      end)

      :ok
    end

    @doc """
    The steps grouped into runs, `{:state, verb, args}` for a `given` or `actor`
    and `{:run, :browser | :live, steps}` for the rest: an `act` alone, and
    every other step between two acts as one script.
    """
    @spec placed([{atom(), list()}]) :: [tuple()]
    def placed(steps) do
      steps
      |> Enum.reduce([], fn
        {verb, args}, runs when verb in [:given, :actor] ->
          [{:state, verb, args} | runs]

        {:act, _args} = step, runs ->
          [{:run, needs(step), [step]} | runs]

        step, [{:run, script_needs, [{first, _} | _] = script} | runs] when first != :act ->
          [{:run, merge(script_needs, needs(step)), script ++ [step]} | runs]

        step, runs ->
          [{:run, needs(step), [step]} | runs]
      end)
      |> Enum.reverse()
    end

    @doc "What a step needs, `:browser` or `:live`: its own `needs:`, else `:browser` for an act and `:live` for the rest."
    @spec needs({atom(), list()}) :: :browser | :live
    def needs({verb, args}) do
      case args |> meta() |> Keyword.get(:needs) do
        nil -> if verb == :act, do: :browser, else: :live
        declared -> declared
      end
    end

    defp merge(:browser, _), do: :browser
    defp merge(_, other), do: other

    defp meta(args) do
      case List.last(args) do
        opts when is_list(opts) and opts != [] ->
          if Keyword.keyword?(opts), do: Keyword.take(opts, @meta), else: []

        _ ->
          []
      end
    end

    defp run_state(%{smoke?: smoke?} = state, needs) do
      browser? = smoke? and needs == :browser

      conn =
        if browser?,
          do: state.browser_conn,
          else: state[:signed_in] || Phoenix.ConnTest.build_conn()

      %{state | browser?: browser?, conn: conn}
    end

    defp settle(done, before), do: %{done | browser?: before.browser?, conn: before.conn}

    defp apply_state(:given, [opts], state) do
      Enum.reduce(opts, state, fn
        {:run, {pipeline, instruction}}, state ->
          {tenant, scope} = Lagrange.Engine.Test.Glue.impl().tenant()
          parked = Lagrange.Engine.Test.run(pipeline, instruction, scope: scope)
          Map.merge(state, %{tenant: tenant, scope: scope, parked: parked})

        {key, _value}, state ->
          fail(state, "given #{key}: is not a given this kit knows")
      end)
    end

    defp apply_state(:actor, [actor], state) do
      state = Map.put(state, :actor, actor)

      case state.options[:sign_in_as] || SignIn.sign_in_as() do
        nil ->
          state

        named ->
          {conn, tenant} = SignIn.run_as(named, Phoenix.ConnTest.build_conn(), actor)
          state |> Map.put_new(:tenant, tenant) |> Map.put(:signed_in, conn)
      end
    end

    defp act(:visit, [:run | _], %{browser?: true, parked: %{gate: %{id: gate_id}}} = state) do
      session =
        state
        |> browser_session()
        |> PhoenixTest.visit("#{state.options[:gate_path]}/#{gate_id}")

      browser(state, fn -> PhoenixTest.assert_has(session, "[data-phx-main].phx-connected") end)
      Map.merge(state, %{view: session, gate_id: gate_id})
    end

    defp act(:visit, [:run | _], %{parked: %{gate: %{id: gate_id}}, scope: scope} = state) do
      session = %{
        "scope" => scope,
        "gate_id" => gate_id,
        "gate_pane" => state.options[:gate_pane]
      }

      {:ok, view, _html} =
        Phoenix.LiveViewTest.__isolated__(state.conn, endpoint(state), RunHost, session: session)

      Map.merge(state, %{view: view, gate_id: gate_id})
    end

    defp act(:visit, [:run | _], state),
      do: fail(state, "visit :run needs a run parked at a gate")

    defp act(:visit, [path | _], %{browser?: true} = state) when is_binary(path),
      do: Map.put(state, :view, state |> browser_session() |> PhoenixTest.visit(path))

    defp act(:visit, [path | _], state) when is_binary(path) do
      conn = Phoenix.ConnTest.dispatch(state.conn, endpoint(state), :get, path)

      case Phoenix.LiveViewTest.__live__(conn, path, []) do
        {:ok, view, _html} -> state |> Map.put(:view, view) |> keep_session(conn)
        {:error, reason} -> fail(state, "visit #{path} was refused: #{inspect(reason)}")
      end
    end

    defp act(:fill, [values], state),
      do: %{state | fills: Map.merge(state.fills, stringify(values))}

    defp act(:press, [control | _] = args, state) when is_binary(control) or is_list(control) do
      {target, values} = Control.target(args)
      press(target, Map.merge(state.fills, stringify(Keyword.drop(values, @meta))), state)
      %{state | fills: %{}}
    end

    defp act(verb, [action | rest], %{browser?: true} = state) when verb in [:press, :answer] do
      values = Map.merge(state.fills, stringify(Keyword.drop(List.first(rest) || [], @meta)))

      browser(state, fn ->
        for {field, value} <- values do
          browser_case(state).fill_selector(state.view, field_control(field), to_string(value))
        end

        browser_case(state).click_selector(state.view, selector({:action, action}))
      end)

      %{state | fills: %{}}
    end

    defp act(verb, [action | rest], state) when verb in [:press, :answer] do
      values = Map.merge(state.fills, stringify(Keyword.drop(List.first(rest) || [], @meta)))
      selector = "[data-part='gate-action'][data-action='#{action}']"

      if !has_element?(state.view, selector),
        do: fail(state, "#{verb} #{inspect(action)}: no #{action} button is drawn")

      value =
        state.view
        |> element(selector)
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.attribute("value")
        |> List.first()

      state.view
      |> form("#gate-#{state.gate_id}-form", values)
      |> render_submit(%{"action" => value})

      %{state | fills: %{}}
    end

    defp act(:act, [target | rest], state) do
      opts = List.first(rest) || []
      {module, fun} = if is_atom(target), do: {state.context.module, target}, else: target

      try do
        attempt(module, fun, opts, state)
      rescue
        error in ExUnit.AssertionError ->
          scenario = if opts[:scenario], do: " (#{opts[:scenario]})", else: ""
          message = "#{journey_step(state)}: act #{inspect(fun)}#{scenario}: #{error.message}"
          reraise %{error | message: message}, __STACKTRACE__
      end

      state
    end

    defp act(:expect, [opts], state) do
      Enum.each(Keyword.drop(opts, @meta), &expectation(&1, state))
      state
    end

    defp press(target, values, %{browser?: true} = state) do
      browser(state, fn ->
        for {field, value} <- values do
          browser_case(state).fill_selector(state.view, "[name='#{field}']", to_string(value))
        end

        case target do
          {:text, label} -> PhoenixTest.click_button(state.view, label)
          css -> browser_case(state).click_selector(state.view, css)
        end
      end)
    end

    defp press(target, values, %{view: view} = state) do
      case Control.find(render(view), target) do
        {:ok, {:submit, selector, own}} ->
          view |> form(selector, values) |> render_submit(own)

        {:ok, {:click, selector, filter}} ->
          view |> element(selector, filter) |> render_click()

        {:error, reason} ->
          fail(state, "press #{named(target)}: #{reason}")
      end
    rescue
      error in ArgumentError ->
        fail(state, "press #{named(target)}: #{Exception.message(error)}")
    end

    defp press(target, _values, state),
      do: fail(state, "press #{named(target)}: no page was visited")

    defp named({:text, label}), do: "text: #{inspect(label)}"
    defp named(css), do: inspect(css)

    defp expectation({:shows, things}, %{browser?: true} = state) do
      for thing <- List.wrap(things),
          do: browser(state, fn -> assert_drawn(state.view, selector(thing)) end)
    end

    defp expectation({:hides, things}, %{browser?: true} = state) do
      for thing <- List.wrap(things),
          do: browser(state, fn -> refute_drawn(state.view, selector(thing)) end)
    end

    defp expectation({:decided, action}, %{browser?: true, view: session} = state) do
      browser(state, fn -> PhoenixTest.assert_has(session, selector({:part, "decided"})) end)
      expectation({:decided, action}, %{state | browser?: false})
    end

    defp expectation({:shows, things}, state) do
      for thing <- List.wrap(things),
          !drawn?(state.view, selector(thing)),
          do: fail(state, "expect shows #{inspect(thing)}: it is not drawn")
    end

    defp expectation({:hides, things}, state) do
      for thing <- List.wrap(things),
          drawn?(state.view, selector(thing)),
          do: fail(state, "expect hides #{inspect(thing)}: it is drawn")
    end

    defp expectation({:decided, action}, state) do
      gate = Ash.get!(Lagrange.Engine.Gate, state.gate_id, scope: state.scope, authorize?: false)
      decided = gate.decision && gate.decision["action"]

      if decided != to_string(action),
        do:
          fail(
            state,
            "expect decided #{inspect(action)}: the gate was decided as #{inspect(decided)}"
          )
    end

    defp expectation({key, _value}, state),
      do: fail(state, "expect #{key}: is not an expectation this kit knows")

    defp drawn?(view, {css, text}), do: has_element?(view, css, text)
    defp drawn?(view, css), do: has_element?(view, css)

    defp assert_drawn(session, {css, text}), do: PhoenixTest.assert_has(session, css, text: text)
    defp assert_drawn(session, css), do: PhoenixTest.assert_has(session, css)

    defp refute_drawn(session, {css, text}), do: PhoenixTest.refute_has(session, css, text: text)
    defp refute_drawn(session, css), do: PhoenixTest.refute_has(session, css)

    defp browser_session(%{actor: _actor, tenant: tenant} = state),
      do: browser_case(state).sign_in(state.conn, tenant)

    defp browser_session(state), do: state.conn

    defp keep_session(%{signed_in: _before} = state, conn),
      do: %{state | signed_in: conn, conn: conn}

    defp keep_session(state, _conn), do: state

    defp endpoint(state), do: Keyword.fetch!(state.options, :endpoint)
    defp browser_case(state), do: Keyword.fetch!(state.options, :browser_case)

    defp selector({:action, name}), do: "[data-part='gate-action'][data-action='#{name}']"
    defp selector({:field, name}), do: "[data-part='gate-field'][data-field='#{name}']"
    defp selector({:option, id}), do: "[data-part='gate-option'][data-option='#{id}']"
    defp selector({:part, part}), do: "[data-part='#{part}']"
    defp selector({:text, text}), do: {"*", text}
    defp selector(css) when is_binary(css), do: css

    defp field_control(field) do
      within = "[data-part='gate-field'][data-field='#{field}']"
      "#{within} input:not([type=hidden]), #{within} textarea"
    end

    @doc false
    def session(context, opts) do
      config =
        context
        |> Map.take(PhoenixTest.Playwright.Config.setup_keys())
        |> PhoenixTest.Playwright.Config.validate!()
        |> Keyword.update(
          :browser_context_opts,
          opts[:browser] || [],
          &Keyword.merge(&1, opts[:browser] || [])
        )

      conn = PhoenixTest.Playwright.Case.new_session(config, context)
      Process.put(@sessions, [{conn.context_id, config[:timeout]} | Process.get(@sessions, [])])
      Map.put(context, :conn, conn)
    end

    defp close_sessions do
      for {id, timeout} <- Process.delete(@sessions) || [],
          do: close_session(id, timeout)
    end

    defp close_session(id, timeout) do
      PlaywrightEx.BrowserContext.close(id, timeout: timeout)
    catch
      :exit, {:timeout, _call} ->
        Logger.warning("browser context #{id} did not close within #{timeout} ms")
    end

    defp attempt(module, fun, opts, state) do
      if state.browser?, do: flush_mailbox()

      context =
        if state.browser?,
          do: session(state.context, opts),
          else: Map.put(state.context, :conn, state.conn)

      apply(module, fun, [context])
    after
      views = live_views()
      close_sessions()
      await_down(views)
    end

    @doc false
    def live_views do
      case LagrangeTestKit.Owner.lookup() do
        nil -> []
        owner -> for pid <- LagrangeTestKit.Owner.members(owner), live_view?(pid), do: pid
      end
    end

    defp live_view?(pid) do
      match?(
        {{:dictionary, :"$process_label"}, {Phoenix.LiveView, _view, _topic}},
        Process.info(pid, {:dictionary, :"$process_label"})
      )
    end

    @doc false
    def await_down(pids, timeout \\ 5_000) do
      deadline = System.monotonic_time(:millisecond) + LagrangeTestKit.Load.scale(timeout)
      refs = for pid <- pids, do: {Process.monitor(pid), pid}
      Enum.each(refs, &down(&1, deadline))
    end

    defp down({ref, pid}, deadline) do
      receive do
        {:DOWN, ^ref, :process, ^pid, _reason} -> :ok
      after
        max(deadline - System.monotonic_time(:millisecond), 0) ->
          Process.demonitor(ref, [:flush])
          Logger.warning("journey: #{inspect(pid)} still running after its session closed")
      end
    end

    defp flush_mailbox do
      receive do
        _message -> flush_mailbox()
      after
        0 -> :ok
      end
    end

    defp browser(state, drive) do
      drive.()
    rescue
      error in ExUnit.AssertionError -> fail(state, Exception.message(error))
    end

    defp stringify(values), do: Map.new(values, fn {key, value} -> {to_string(key), value} end)

    defp fail(state, message) do
      raise ExUnit.AssertionError, message: "#{journey_step(state)}: #{message}"
    end

    defp journey_step(%{name: name} = state) do
      case state[:at] do
        {ordinal, _verb, _args} -> "journey #{inspect(name)}, step #{ordinal}"
        nil -> "journey #{inspect(name)}"
      end
    end
  end
end
