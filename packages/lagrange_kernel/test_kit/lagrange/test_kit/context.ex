if Mix.env() == :test and Code.ensure_loaded?(LagrangeTestKit.State) do
  defmodule Lagrange.TestKit.Context do
    use Boundary,
      top_level?: true,
      dirty_xrefs: [
        Lagrange.Platform.TestSupport.Generators.Accounts,
        Lagrange.Platform.TestSupport.Generators.Tenancy
      ]

    @moduledoc """
    The records a test names with `given:` (`testing/FR-024`), each built after
    its dependencies through the platform's generators.

    A name is an atom, or `{name, option}` for a builder that takes one:
    `given: [:tenant, scope: :normal_actor]`. A product adds names under
    `config :lagrange_kernel, Lagrange.TestKit.Context, names: [name: {deps, {module, function}}]`;
    the function takes the context built so far and the option. A package
    adds names the same way under its `lagrange_given` app env.
    """
    @moduledoc tier: :public

    alias Lagrange.Platform.TestSupport.Generators

    @builtin [
      tenant: {[], {__MODULE__, :tenant}},
      scope: {[:tenant], {__MODULE__, :scope}},
      member: {[:tenant], {__MODULE__, :member}}
    ]

    @doc "The context `tags[:given]` names, merged over `context`."
    @spec build(map(), map()) :: map()
    def build(tags, context \\ %{}) do
      names = names()

      tags
      |> Map.get(:given, [])
      |> List.wrap()
      |> Enum.map(&entry(&1, names))
      |> Enum.reduce(
        Map.merge(LagrangeTestKit.State.context(), context),
        &put(&1, &2, names, tags)
      )
    end

    @doc """
    Every name `given:` accepts: the built-ins, then each installed package's
    `lagrange_given` app env, a package over the packages it depends on, then
    the product's config.
    """
    @spec names() :: keyword()
    def names do
      [@builtin | package_names()]
      |> Enum.concat([
        Lagrange.Config.get_env(:lagrange_kernel, __MODULE__, []) |> Keyword.get(:names, [])
      ])
      |> Enum.reduce(&Keyword.merge(&2, &1))
    end

    defp package_names do
      for {app, _description, _version} <- Application.loaded_applications(),
          names = Application.get_env(app, :lagrange_given),
          names != nil do
        {app, names}
      end
      |> Enum.sort_by(fn {app, _names} -> {MapSet.size(closure(app)), app} end)
      |> Enum.map(fn {_app, names} -> names end)
    end

    defp closure(app, seen \\ MapSet.new()) do
      app
      |> Application.spec(:applications)
      |> List.wrap()
      |> Enum.reject(&MapSet.member?(seen, &1))
      |> Enum.reduce(MapSet.put(seen, app), &closure/2)
    end

    defp entry({name, option}, names) when is_atom(name), do: known!(name, option, names)
    defp entry(name, names) when is_atom(name), do: known!(name, nil, names)

    defp known!(name, option, names) do
      if Keyword.has_key?(names, name) do
        {name, option}
      else
        raise ArgumentError,
              "given: #{inspect(name)} is not a context name; the known names are " <>
                inspect(Keyword.keys(names))
      end
    end

    defp put({name, option}, context, names, tags) do
      if Map.has_key?(context, name) do
        context
      else
        {deps, {module, function}} = Keyword.fetch!(names, name)

        context =
          Enum.reduce(deps, context, &put({&1, option_for(&1, tags)}, &2, names, tags))

        Map.put(context, name, apply(module, function, [context, option]))
      end
    end

    defp option_for(name, tags) do
      tags |> Map.get(:given, []) |> List.wrap() |> Enum.find_value(&match_option(&1, name))
    end

    defp match_option({name, option}, name), do: option
    defp match_option(_entry, _name), do: nil

    @doc false
    def tenant(_context, _option), do: Generators.Tenancy.active_tenant()

    @doc false
    def scope(%{tenant: tenant}, option), do: scope_for(tenant, option)

    @doc """
    A scope for `tenant` (a tenant or its id). `actor` is nil, `:normal_actor`,
    `:platform_admin` or an actor.
    """
    @spec scope_for(struct() | String.t(), term()) :: Lagrange.Scope.t()
    def scope_for(tenant, actor \\ nil) do
      {:ok, scope} = Lagrange.Scope.for_tenant(tenant, actor: actor(actor))
      scope
    end

    @doc "The Ash options that scope a call to `tenant` (a tenant or its id)."
    @spec tenant_opts(struct() | String.t()) :: keyword()
    def tenant_opts(%{id: id}), do: tenant_opts(id)
    def tenant_opts(id) when is_binary(id), do: [context: %{tenant_id: id}]

    @doc "`tenant_opts/1` acting as `actor` (the values `scope_for/2` takes)."
    @spec tenant_opts(struct() | String.t(), term()) :: keyword()
    def tenant_opts(tenant, actor), do: [actor: actor(actor)] ++ tenant_opts(tenant)

    @doc false
    def member(%{tenant: tenant}, _option) do
      {user, _password} = Generators.Accounts.user()
      Generators.Accounts.membership(user, tenant)
      user
    end

    defp actor(nil), do: nil
    defp actor(:normal_actor), do: Generators.Accounts.normal_actor()
    defp actor(:platform_admin), do: Generators.Accounts.platform_admin()
    defp actor(actor), do: actor
  end
end
