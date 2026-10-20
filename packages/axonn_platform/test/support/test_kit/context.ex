defmodule Axonn.TestKit.Context do
  @moduledoc """
  The records a test names with `given:` (`testing/FR-024`), each built after
  its dependencies through the platform's generators.

  A name is an atom, or `{name, option}` for a builder that takes one:
  `given: [:tenant, scope: :normal_actor]`. A product adds names under
  `config :axonn_platform, Axonn.TestKit.Context, names: [name: {deps, {module, function}}]`;
  the function takes the context built so far and the option.
  """

  alias Axonn.Platform.TestSupport.Generators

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
    |> Enum.reduce(Map.merge(Axonn.TestKit.State.context(), context), &put(&1, &2, names, tags))
  end

  @doc "Every name `given:` accepts."
  @spec names() :: keyword()
  def names do
    Keyword.merge(
      @builtin,
      Axonn.Config.get_env(:axonn_platform, __MODULE__, []) |> Keyword.get(:names, [])
    )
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
  def scope(%{tenant: tenant}, option) do
    {:ok, scope} = Axonn.Scope.for_tenant(tenant.id, actor: actor(option))
    scope
  end

  @doc false
  def member(%{tenant: tenant}, _option) do
    {user, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(user, tenant)
    user
  end

  defp actor(nil), do: nil
  defp actor(:normal_actor), do: Generators.Accounts.normal_actor()
  defp actor(:platform_admin), do: Generators.Accounts.platform_admin()
end
