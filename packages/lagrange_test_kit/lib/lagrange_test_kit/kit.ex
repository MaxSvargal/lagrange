defmodule LagrangeTestKit.Kit do
  @moduledoc """
  The anatomy of a verification kit (`testing/FR-1267`): the module a
  package that defines a Spark DSL extension ships in its `test_kit/` for
  the extensions it covers. Kits are found among the loaded applications'
  modules by this behaviour; a product names none and runs them through
  `use LagrangeTestKit.Laws, domains: [...]`. `check/1` is the kits check.
  """
  @moduledoc tier: :public

  @typedoc """
  A derived checker: `key` is its subject key, `requirement` the id it
  grades, `mutant` the smallest declaration edit it must catch, `covers` the
  fact kinds it holds and `run` the check of one declaration, which raises
  on a failure.
  """
  @type law :: %{
          required(:key) => atom(),
          required(:requirement) => String.t() | nil,
          required(:mutant) => term(),
          required(:covers) => [atom()],
          required(:run) => (module() -> term())
        }

  @typedoc "A fact of a declaration a kit can hold: its kind and name."
  @type fact :: {kind :: atom(), name :: term()}

  @typedoc "A fact no checker holds, with why."
  @type escape :: {kind :: atom(), name :: term(), reason :: String.t()}

  @type finding :: %{required(:part) => atom(), optional(atom()) => term()}

  @callback extensions() :: [module()]
  @callback verifiers(extension :: module()) :: [module()]
  @callback generators(extension :: module()) :: [term()]
  @callback laws(extension :: module()) :: [law()]
  @callback facts(declaration :: module()) :: [fact()]
  @callback custom(declaration :: module()) :: [escape()]
  @callback ceiling() :: Path.t() | nil

  @doc "Runs every derived law of the domains, and raises naming each that fails."
  @callback assert_laws(domains :: [module()], opts :: keyword()) :: :ok
  @optional_callbacks assert_laws: 2

  @doc "The kits among the modules of the loaded applications, sorted."
  @spec all() :: [module()]
  def all, do: Enum.sort(modules(behaviour: __MODULE__))

  # The kit's own finder (`testing/FR-12204`): it depends on no package that holds one.
  Module.register_attribute(__MODULE__, :gatehouse_finder, persist: true)
  @gatehouse_finder {:modules, 1}
  defp modules(behaviour: behaviour) do
    for {app, _desc, _vsn} <- Application.loaded_applications(),
        kit_app?(app),
        {:ok, modules} = :application.get_key(app, :modules),
        module <- modules,
        Code.ensure_loaded?(module),
        implements?(module, behaviour),
        uniq: true,
        do: module
  end

  @doc false
  @spec for_declaration(module(), [module()]) :: [module()]
  def for_declaration(declaration, kits \\ all()) do
    used = extensions_of(declaration)
    Enum.filter(kits, fn kit -> Enum.any?(kit.extensions(), &(&1 in used)) end)
  end

  @doc false
  @spec laws_for(module(), [module()]) :: [map()]
  def laws_for(declaration, kits \\ all()) do
    used = extensions_of(declaration)

    for kit <- for_declaration(declaration, kits),
        extension <- kit.extensions(),
        extension in used,
        law <- kit.laws(extension),
        do:
          Map.merge(law, %{
            kit: kit,
            extension: extension,
            declaration: declaration,
            subject: "#{inspect(declaration)}/#{law.key}"
          })
  end

  @doc """
  The kits check: a finding for each extension of `apps` no kit covers
  (`part: :kit`), and each kit's missing part: no laws, a law with no
  `mutant`, a law with no `requirement` or one `openspec/` does not declare,
  no `ceiling`. Options: `apps:` (default every loaded application),
  `kits:` (default `all/0`), `requirements:` (the declared ids; default
  read from the nearest `openspec/`, `:any` to skip).
  """
  @spec check(keyword()) :: [finding()]
  def check(opts \\ []) do
    kits = Keyword.get_lazy(opts, :kits, &all/0)

    apps =
      Keyword.get_lazy(opts, :apps, fn ->
        Enum.map(Application.loaded_applications(), &elem(&1, 0))
      end)

    known = Keyword.get_lazy(opts, :requirements, &requirements/0)

    uncovered =
      for app <- Enum.sort(apps),
          extension <- uncovered(defined_extensions(app), kits),
          do: %{part: :kit, package: app, extension: extension}

    uncovered ++ Enum.flat_map(kits, &parts(&1, known))
  end

  @doc """
  The extensions among `extensions` that no kit of `kits` lists: the set the
  kits check names (`testing/FR-1267`) and a laws module reports for a
  resource with no law (`testing/FR-1641`).
  """
  @spec uncovered([module()], [module()]) :: [module()]
  def uncovered(extensions, kits \\ all()) do
    covered = kits |> Enum.flat_map(& &1.extensions()) |> MapSet.new()
    Enum.reject(extensions, &MapSet.member?(covered, &1))
  end

  @doc false
  @spec describe(finding()) :: String.t()
  def describe(%{part: :kit} = f),
    do: "#{f.package}: extension #{inspect(f.extension)} has no kit"

  def describe(%{law: key} = f),
    do: "#{inspect(f.kit)}: law #{inspect(key)} of #{inspect(f.extension)} lacks #{f.part}"

  def describe(f), do: "#{inspect(f.kit)}: lacks #{f.part}"

  defp parts(kit, known) do
    ceiling = if kit.ceiling() in [nil, ""], do: [%{kit: kit, part: :ceiling}], else: []

    laws =
      for extension <- kit.extensions(), finding <- law_parts(kit, extension, known), do: finding

    laws ++ ceiling
  end

  defp law_parts(kit, extension, known) do
    case kit.laws(extension) do
      [] ->
        [%{kit: kit, extension: extension, part: :laws}]

      laws ->
        for law <- laws,
            part <- missing(law, known),
            do: %{kit: kit, extension: extension, law: law.key, part: part}
    end
  end

  defp missing(law, known) do
    mutant = if blank?(Map.get(law, :mutant)), do: [:mutant], else: []

    requirement =
      case Map.get(law, :requirement) do
        id when is_binary(id) and id != "" ->
          if known == :any or MapSet.member?(known, id), do: [], else: [:requirement]

        _none ->
          [:requirement]
      end

    mutant ++ requirement
  end

  defp blank?(value), do: value in [nil, "", []]

  @doc false
  @spec requirements() :: MapSet.t() | :any
  def requirements do
    case Enum.find(["openspec", "../openspec", "../../openspec"], &File.dir?/1) do
      nil ->
        :any

      dir ->
        ["specs/**/spec.md", "changes/*/specs/**/spec.md"]
        |> Enum.flat_map(&Path.wildcard(Path.join(dir, &1)))
        |> Enum.flat_map(fn path ->
          Regex.scan(~r/^### Requirement: `([a-z0-9-]+\/FR-\d+)`/m, File.read!(path),
            capture: :all_but_first
          )
        end)
        |> List.flatten()
        |> MapSet.new()
    end
  end

  @doc false
  @spec extensions_of(module()) :: [module()]
  def extensions_of(declaration) do
    if Code.ensure_loaded?(declaration) and function_exported?(declaration, :spark_dsl_config, 0) do
      try do
        Spark.extensions(declaration)
      rescue
        ArgumentError -> []
      end
    else
      []
    end
  end

  defp defined_extensions(app) do
    case :application.get_key(app, :modules) do
      {:ok, modules} ->
        modules
        |> Enum.filter(&(Code.ensure_loaded?(&1) and implements?(&1, Spark.Dsl.Extension)))
        |> Enum.sort()

      :undefined ->
        []
    end
  end

  defp kit_app?(app) do
    app == :lagrange_test_kit or
      :lagrange_test_kit in (Application.spec(app, :applications) || []) or
      :lagrange_test_kit in (Application.spec(app, :optional_applications) || [])
  end

  defp implements?(module, behaviour) do
    behaviours =
      module.module_info(:attributes) |> Keyword.get_values(:behaviour) |> List.flatten()

    behaviour in behaviours
  end
end
