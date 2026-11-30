defmodule LagrangeTestKit.Kit do
  @moduledoc """
  The verification kit a Spark DSL package ships in its `test_kit/`
  (`testing/FR-1267`): for each extension it covers, its compile-time
  verifiers, its generators, its laws, its `custom` escapes, and the
  inventory facts of a module, with one ceiling file for the kit.

  A law is `%{key:, requirement:, mutant:, run:}`: `run` takes a resource
  and returns `{:error, message}` when the resource breaks the law;
  `mutant` is the declaration edit the law must catch. A fact is
  `%{kind:, name:, checker:}`, `checker` the key of the law that holds it
  or `nil`; a `custom` entry is `{kind, name, reason}`. Kits are found by
  this behaviour among the modules of `:lagrange_test_kit` and of every
  loaded application that depends on it; a product runs them through
  `use LagrangeTestKit.Laws, domains: [...]`.
  """
  @moduledoc tier: :extension

  @type law :: %{
          key: atom(),
          requirement: String.t(),
          mutant: term(),
          run: (module() -> term())
        }

  @callback extensions() :: [module()]
  @callback verifiers(extension :: module()) :: [module()]
  @callback generators(extension :: module()) :: [term()]
  @callback laws(extension :: module()) :: [law()]
  @callback facts(module()) :: [map()]
  @callback custom(extension :: module()) :: [term()]
  @callback ceiling() :: Path.t()

  @parts [extensions: 0, verifiers: 1, generators: 1, laws: 1, facts: 1, custom: 1, ceiling: 0]
  @law_parts [:key, :requirement, :mutant, :run]

  @type finding :: %{kind: atom(), message: String.t()} | map()

  @doc "The kits among `modules`, else among the modules of the applications that can hold one."
  @spec kits([module()] | nil) :: [module()]
  def kits(modules \\ nil), do: Enum.filter(modules || modules(), &implements?(&1, __MODULE__))

  @doc "The kits of `kits` covering an extension of `resource`."
  @spec covering(module(), [module()]) :: [module()]
  def covering(resource, kits \\ kits()) do
    extensions = Spark.extensions(resource)
    Enum.filter(kits, fn kit -> Enum.any?(kit.extensions(), &(&1 in extensions)) end)
  end

  @doc "Each `{kit, extension, law}` that holds for `resource`."
  @spec laws_for(module(), [module()]) :: [{module(), module(), law()}]
  def laws_for(resource, kits \\ kits()) do
    extensions = Spark.extensions(resource)

    for kit <- covering(resource, kits),
        extension <- kit.extensions(),
        extension in extensions,
        law <- kit.laws(extension),
        do: {kit, extension, law}
  end

  @doc "The subject key a law runs under for `resource`."
  @spec subject(module(), law(), module()) :: String.t()
  def subject(kit, law, resource), do: "#{inspect(kit)}##{law.key}/#{inspect(resource)}"

  @doc "Runs the law `key` of `kit` on `resource`, flunking with its message when it breaks."
  @spec run!(module(), module(), module(), atom()) :: :ok
  def run!(kit, extension, resource, key) do
    law = Enum.find(kit.laws(extension), &(&1.key == key))

    case law.run.(resource) do
      {:error, message} ->
        raise ExUnit.AssertionError,
          message: "#{subject(kit, law, resource)} (#{law.requirement}): #{message}"

      _held ->
        :ok
    end
  end

  @doc """
  The inventory of `resources` (`testing/FR-1268`): each fact a covering
  kit's `facts/1` lists, as `:covered` with the law its `checker:` names,
  `:custom` with the reason of a `{kind, name, reason}` entry of the kit's
  `custom/1`, or `:uncovered`.
  """
  @spec inventory([module()], [module()]) :: [map()]
  def inventory(resources, kits \\ kits()) do
    for resource <- resources,
        kit <- covering(resource, kits),
        fact <- kit.facts(resource) do
      extensions = Enum.filter(kit.extensions(), &(&1 in Spark.extensions(resource)))
      law = Enum.find(Enum.flat_map(extensions, &kit.laws/1), &(&1.key == fact[:checker]))
      custom = Enum.find(Enum.flat_map(extensions, &kit.custom/1), &custom?(&1, fact))
      row = %{resource: resource, kit: kit, kind: fact.kind, name: fact.name}

      cond do
        fact[:checker] && law ->
          Map.merge(row, %{
            status: :covered,
            checker: law.key,
            requirement: law.requirement,
            mutant: law.mutant
          })

        custom ->
          Map.merge(row, %{status: :custom, reason: elem(custom, 2)})

        true ->
          Map.put(row, :status, :uncovered)
      end
    end
  end

  defp custom?({kind, name, _reason}, fact), do: kind == fact.kind and name == fact.name
  defp custom?(_entry, _fact), do: false

  @doc """
  The kits check: each extension among `modules` that no kit covers,
  naming its package; each kit missing a part, naming the part; each law
  missing a part, naming the kit, the law's key and the part; and, with
  `specs:` a specs directory, each law whose requirement no spec declares.
  """
  @spec findings([module()] | nil, keyword()) :: [finding()]
  def findings(modules \\ nil, opts \\ []) do
    modules = modules || modules()
    kits = kits(modules)

    covered =
      kits |> Enum.filter(&exports?(&1, :extensions, 0)) |> Enum.flat_map(& &1.extensions())

    declared = opts[:specs] && declared_requirements(opts[:specs])

    uncovered =
      for extension <- modules,
          implements?(extension, Spark.Dsl.Extension),
          extension not in covered do
        %{
          kind: :no_kit,
          package: package(extension),
          extension: extension,
          message: "#{package(extension)}: extension #{inspect(extension)} has no kit"
        }
      end

    uncovered ++ Enum.flat_map(kits, &kit_findings(&1, declared))
  end

  defp kit_findings(kit, declared) do
    missing =
      for {part, arity} <- @parts, not exports?(kit, part, arity) do
        %{kind: :missing_part, kit: kit, part: part, message: "#{inspect(kit)}: no #{part}"}
      end

    if missing == [] do
      for extension <- kit.extensions(),
          law <- kit.laws(extension),
          finding <- law_findings(kit, law, declared),
          do: finding
    else
      missing
    end
  end

  defp law_findings(kit, law, declared) do
    key = Map.get(law, :key)

    parts =
      for part <- @law_parts, Map.get(law, part) in [nil, ""] do
        %{
          kind: :missing_part,
          kit: kit,
          law: key,
          part: part,
          message: "#{inspect(kit)}: law #{inspect(key)} has no #{part}"
        }
      end

    requirement = Map.get(law, :requirement)

    if declared && requirement not in [nil, ""] && not MapSet.member?(declared, requirement) do
      [
        %{
          kind: :unknown_requirement,
          kit: kit,
          law: key,
          requirement: requirement,
          message:
            "#{inspect(kit)}: law #{inspect(key)} grades #{requirement}, which no spec declares"
        }
        | parts
      ]
    else
      parts
    end
  end

  defp declared_requirements(specs) do
    specs
    |> Path.join("**/spec.md")
    |> Path.wildcard()
    |> Enum.flat_map(fn file ->
      Regex.scan(~r/^### Requirement: `([a-z0-9-]+\/FR-\d+)`/m, File.read!(file),
        capture: :all_but_first
      )
    end)
    |> List.flatten()
    |> MapSet.new()
  end

  defp modules do
    for {app, _description, _version} <- Application.loaded_applications(),
        kit_app?(app),
        {:ok, modules} <- [:application.get_key(app, :modules)],
        module <- modules,
        do: module
  end

  defp kit_app?(:lagrange_test_kit), do: true

  defp kit_app?(app) do
    deps = Application.spec(app, :applications) || []
    optional = Application.spec(app, :optional_applications) || []
    :lagrange_test_kit in deps or :lagrange_test_kit in optional
  end

  defp package(module), do: Application.get_application(module) || :unknown

  defp exports?(module, name, arity),
    do: Code.ensure_loaded?(module) and function_exported?(module, name, arity)

  defp implements?(module, behaviour) do
    Code.ensure_loaded?(module) and
      behaviour in (module.module_info(:attributes)
                    |> Keyword.get_values(:behaviour)
                    |> List.flatten())
  end
end
