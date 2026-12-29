defmodule Lagrange.Discovery do
  @moduledoc """
  Finds modules by what they are (`testing/FR-12204`). A caller writes the
  behaviour or the function it looks for as a literal, and the dependency
  graph links it to the modules that have it.
  """
  @moduledoc tier: :extension

  use Boundary, top_level?: true, deps: []

  Module.register_attribute(__MODULE__, :gatehouse_finder, persist: true)
  @gatehouse_finder {:modules, 1}

  @doc """
  The modules of the loaded applications, and those only loaded, that have
  the behaviour or export the function, each once, sorted.

      Lagrange.Discovery.modules(behaviour: MyApp.Listener)
      Lagrange.Discovery.modules(exports: {:__routes__, 0})
      Lagrange.Discovery.modules(exports: {:__routes__, 0}, named: ".Router")

  A query loads every module it looks at. `named:`, second in the list, gives
  the end of the name, and a module of another name is neither loaded nor
  returned. The dependency graph ignores it and links each module that has the
  behaviour or the function.
  """
  @spec modules([
          {:behaviour, module()} | {:exports, {atom(), arity()}} | {:named, String.t()},
          ...
        ]) :: [module()]
  def modules([{kind, wanted}]) when kind in [:behaviour, :exports],
    do: modules([{kind, wanted}, named: ""])

  def modules([{kind, wanted}, {:named, ending}]) when kind in [:behaviour, :exports] do
    listed =
      for {app, _description, _version} <- Application.loaded_applications(),
          module <- Application.spec(app, :modules) || [],
          do: module

    loaded = for {module, _file} <- :code.all_loaded(), do: module

    modules =
      for module <- Enum.uniq(listed ++ loaded),
          String.ends_with?(Atom.to_string(module), ending),
          do: module

    Code.ensure_all_loaded(modules)

    modules |> Enum.filter(&has?(&1, kind, wanted)) |> Enum.sort()
  end

  defp has?(module, :exports, {name, arity}), do: function_exported?(module, name, arity)

  defp has?(module, :behaviour, behaviour) do
    function_exported?(module, :module_info, 1) and
      Enum.any?(
        module.module_info(:attributes),
        fn {key, values} -> key in [:behaviour, :behavior] and behaviour in values end
      )
  end
end
