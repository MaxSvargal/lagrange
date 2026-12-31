if Mix.env() == :test do
  defmodule LagrangeWeb.ScreenActions do
    @moduledoc """
    A product screen's controls answer through their actions
    (`verification/FR-1237`):

        use LagrangeWeb.ScreenActions,
          route: "/notes",
          control: "[data-action]",
          map: &MyAppWeb.Controls.action/1

    `map` turns a control's attributes (a map of name to value) into
    `{resource, action, record_id}`, or nil for a control that names no
    action, which fails the suite. In one fresh tenant of the product module
    (`Lagrange.Examples.Product`, `product:`), seeded by `seed:` (a function
    of the tenant), the suite mounts the route as each actor kind, signed in
    by `sign_in:` (a function of the conn, the actor and the tenant; default
    `Lagrange.TestKit.SignIn.sign_in/3` with the tenant), and checks:

    - an enabled control is drawn exactly when `Ash.can?` allows its action
      for the actor and record;
    - the event of a control a refused kind does not get, sent as that kind,
      changes no row and shows a refusal (`LagrangeTestKit.Refusals`);
    - pressing an allowed control runs its action, and no other write;
    - a disabled control states why, in `title` or `aria-describedby`.

    The control's event is its `phx-click`, its values its `phx-value-*`
    attributes. The test module sets `@endpoint`.
    """
    @moduledoc tier: :public

    use Boundary, top_level?: true

    @compile {:no_warn_undefined, [LagrangeTestKit.Owner, LagrangeTestKit.Refusals]}

    alias Lagrange.Examples.{Given, Product}

    @writes [:create, :update, :destroy, :action]

    defmacro __using__(opts) do
      quote do
        @tag subject: "#{unquote(opts[:route])}/screen_actions"
        test "#{unquote(opts[:route])}: every control answers through its action" do
          LagrangeWeb.ScreenActions.assert!(Keyword.put(unquote(opts), :endpoint, @endpoint))
        end
      end
    end

    @doc "Runs the four checks; raises naming each failing control."
    @spec assert!(keyword()) :: :ok
    def assert!(opts) do
      case check(opts) do
        [] -> :ok
        failures -> raise ExUnit.AssertionError, message: Enum.join(failures, "\n")
      end
    end

    @doc "The failures of the screen's controls, or none."
    @spec check(keyword()) :: [String.t()]
    def check(opts) do
      product = Product.impl(opts[:product])
      tenant = product.tenant([])
      if seed = opts[:seed], do: seed.(tenant)
      kinds = Keyword.get_lazy(opts, :kinds, &product.actor_kinds/0)

      screens =
        for kind <- kinds do
          {actor, scope} = Given.actor(kind, tenant, product)
          {kind, actor, scope, controls(opts, actor, tenant, scope)}
        end

      drawn = drawn(screens)
      forged = for screen <- screens, failure <- forge(screen, drawn, opts, tenant), do: failure
      pressed = for screen <- screens, failure <- press(screen, opts, tenant), do: failure

      shown =
        for {kind, _actor, _scope, controls} <- screens,
            failure <- shown(kind, controls),
            do: failure

      shown ++ forged ++ pressed
    end

    defp controls(opts, actor, tenant, scope) do
      {:ok, _view, html} = mount(opts, actor, tenant)

      html
      |> LazyHTML.from_fragment()
      |> LazyHTML.query(Keyword.fetch!(opts, :control))
      |> Enum.map(fn node ->
        attributes = node |> LazyHTML.attributes() |> List.first() |> Map.new()
        mapped = opts[:map].(attributes)

        %{
          attributes: attributes,
          mapped: mapped,
          disabled?: Map.has_key?(attributes, "disabled"),
          allowed?: mapped && allowed?(mapped, actor, scope)
        }
      end)
    end

    defp mount(opts, actor, tenant) do
      conn =
        Phoenix.ConnTest.build_conn()
        |> sign_in(opts, actor, tenant)
        |> Phoenix.ConnTest.dispatch(opts[:endpoint], :get, opts[:route], nil)

      Phoenix.LiveViewTest.__live__(conn, opts[:route], [])
    end

    defp sign_in(conn, opts, actor, tenant) do
      case opts[:sign_in] do
        nil -> Lagrange.TestKit.SignIn.sign_in(conn, actor, tenant: tenant.id)
        fun -> fun.(conn, actor, tenant)
      end
    end

    defp allowed?({resource, action, id}, actor, scope) do
      record = Ash.get!(resource, id, authorize?: false, scope: scope)
      Ash.can?({record, action}, actor, scope: scope, maybe_is: false, run_queries?: true)
    end

    defp shown(kind, controls) do
      for control <- controls, failure = shown_failure(kind, control), do: failure
    end

    defp shown_failure(kind, %{mapped: nil} = control),
      do: "#{inspect(kind)}: control #{describe(control)} names no action the product declares"

    defp shown_failure(kind, %{disabled?: true, attributes: attributes} = control) do
      if Map.get(attributes, "title", "") == "" and
           Map.get(attributes, "aria-describedby", "") == "",
         do: "#{inspect(kind)}: control #{describe(control)} is disabled and states no reason"
    end

    defp shown_failure(kind, %{allowed?: false} = control),
      do: "#{inspect(kind)}: control #{describe(control)} is shown, yet Ash.can? false"

    defp shown_failure(_kind, _control), do: nil

    defp drawn(screens) do
      for {_kind, _actor, _scope, controls} <- screens,
          %{mapped: mapped, disabled?: false} = control <- controls,
          mapped != nil,
          uniq: true,
          do: Map.take(control, [:attributes, :mapped])
    end

    defp forge({kind, actor, scope, controls}, drawn, opts, tenant) do
      own = MapSet.new(for %{disabled?: false, allowed?: true, mapped: m} <- controls, do: m)

      for %{mapped: {resource, action, _id} = mapped} = control <- drawn,
          not MapSet.member?(own, mapped),
          failure = unowned(kind, control, resource, action, opts, actor, tenant, scope),
          do: failure
    end

    defp unowned(
           kind,
           %{mapped: mapped, attributes: attributes} = control,
           resource,
           action,
           opts,
           actor,
           tenant,
           scope
         ) do
      if allowed?(mapped, actor, scope),
        do: "#{inspect(kind)}: control #{describe(control)} is not drawn, yet Ash.can? true",
        else:
          forged(
            kind,
            control,
            attributes["phx-click"],
            resource,
            action,
            opts,
            actor,
            tenant,
            scope
          )
    end

    defp forged(kind, control, event, resource, _action, opts, actor, tenant, scope) do
      {:ok, view, _html} = mount(opts, actor, tenant)
      before = rows(resource, scope)
      html = Phoenix.LiveViewTest.render_click(view, event, values(control.attributes))

      cond do
        rows(resource, scope) != before ->
          "#{inspect(kind)}: the forged event #{inspect(event)} of #{describe(control)} " <>
            "changed #{inspect(resource)}'s rows"

        not refusal?(html) ->
          "#{inspect(kind)}: the forged event #{inspect(event)} of #{describe(control)} " <>
            "shows no refusal"

        true ->
          nil
      end
    end

    defp press({kind, actor, _scope, controls}, opts, tenant) do
      for %{allowed?: true, disabled?: false, mapped: {resource, action, _id}} = control <-
            controls,
          failure = pressed(kind, control, resource, action, opts, actor, tenant),
          do: failure
    end

    defp pressed(kind, control, resource, action, opts, actor, tenant) do
      {:ok, view, _html} = mount(opts, actor, tenant)

      click = fn ->
        Phoenix.LiveViewTest.render_click(
          view,
          control.attributes["phx-click"],
          values(control.attributes)
        )
      end

      ran = capture(click, Ash.Resource.Info.domain(resource))
      short = Ash.Resource.Info.short_name(resource)

      writes =
        for {run_resource, run_action, type} <- ran,
            type in @writes,
            do: {run_resource, run_action}

      cond do
        writes == [] ->
          "#{inspect(kind)}: pressing #{describe(control)} ran no action, declared #{inspect(action)}"

        Enum.any?(writes, &(&1 != {short, action})) ->
          "#{inspect(kind)}: pressing #{describe(control)} ran " <>
            "#{Enum.map_join(writes, ", ", fn {_r, a} -> inspect(a) end)}, declared #{inspect(action)}"

        true ->
          nil
      end
    end

    # The handler hears every process of the VM: it counts those that run as this
    # test, by `$callers`, `$ancestors` or owner, so its view and that view's tasks.
    defp capture(fun, domain) do
      test = self()
      ref = make_ref()
      handler = "screen-actions-#{inspect(ref)}"

      events = for type <- @writes, do: [:ash, Ash.Domain.Info.short_name(domain), type, :start]

      :telemetry.attach_many(
        handler,
        events,
        fn [_ash, _domain, type, _start], _m, meta, _c ->
          if test in LagrangeTestKit.Owner.chain(),
            do: send(test, {ref, {meta[:resource_short_name], meta[:action], type}})
        end,
        nil
      )

      try do
        fun.()
        collect(ref, [])
      after
        :telemetry.detach(handler)
      end
    end

    defp collect(ref, acc) do
      receive do
        {^ref, ran} -> collect(ref, [ran | acc])
      after
        0 -> Enum.reverse(acc)
      end
    end

    defp values(attributes) do
      for {"phx-value-" <> name, value} <- attributes, into: %{}, do: {name, value}
    end

    defp rows(resource, scope) do
      resource
      |> Ash.read!(authorize?: false, scope: scope)
      |> Enum.map(&Map.drop(&1, [:__meta__, :__metadata__, :aggregates, :calculations]))
      |> Enum.sort_by(&inspect(Map.get(&1, :id)))
    end

    defp refusal?(html) do
      Code.ensure_loaded?(LagrangeTestKit.Refusals) and
        try do
          LagrangeTestKit.Refusals.assert_forbidden(html)
          true
        rescue
          ExUnit.AssertionError -> false
        end
    end

    defp describe(%{attributes: attributes}) do
      attributes
      |> Enum.filter(fn {name, _} ->
        name in ["data-action", "phx-click", "id"] or String.starts_with?(name, "phx-value-")
      end)
      |> Enum.map_join(" ", fn {name, value} -> "#{name}=#{inspect(value)}" end)
      |> then(&"<#{&1}>")
    end
  end
end
