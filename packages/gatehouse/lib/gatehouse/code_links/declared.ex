defmodule Gatehouse.CodeLinks.Declared do
  @moduledoc """
  The links no name in the code gives (`testing/FR-12204`): from the caller of
  a finder to the modules its literal query names, and from a string to the
  Mix task, gate step, module or template it names. A finder is a function a
  module marks with a persisted attribute:

      Module.register_attribute(__MODULE__, :gatehouse_finder, persist: true)
      @gatehouse_finder {:modules, 1}

  A query may end with a literal `named:`, the end of the names. The links
  ignore it and go to every module of the behaviour or the function.
  """

  alias Gatehouse.RawFile
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Reach
  alias Gatehouse.Tests.Settings

  @templates "priv/templates/"

  @doc "The functions the modules of the `records` mark as finders."
  @spec finders(map()) :: MapSet.t(mfa())
  def finders(records) do
    for {_path, record} <- records,
        module <- record.modules,
        {name, arity} <- module.finders,
        into: MapSet.new(),
        do: {module.name, name, arity}
  end

  @doc "`{from, path, module}` for each module the query of a call to one of the `finders` names."
  @spec found(map(), MapSet.t(mfa())) :: [{tuple(), Path.t(), module()}]
  def found(records, finders) do
    modules = for {_path, record} <- records, module <- record.modules, do: module

    for {path, record} <- records,
        {from, :find, {module, {name, query}}, _line} <- record.links,
        {module, name, 1} in finders,
        module <- modules,
        has?(module, query),
        do: {from, path, module.name}
  end

  defp has?(module, {:behaviour, behaviour}), do: behaviour in module.behaviours
  defp has?(module, {:exports, {name, arity}}), do: {:def, name, arity} in module.functions

  @doc """
  `{rule, node, to}` for each string of the scans and of the templates they
  name, `rule` being one of `Gatehouse.CodeLinks.Rules` and `to` a node or `{module, what}` in the terms of `Gatehouse.Tests.Reach`.
  """
  @spec strings(%Closure.Graph{}) :: [{atom(), tuple(), tuple()}]
  def strings(%{reach: reach, settings: settings, root: root}) do
    tasks = Reach.task_names(reach.mods)
    templates = templates(reach.files, settings)

    known = %{
      tasks: Map.new(tasks, fn {name, module} -> {name, [{module, :all}]} end),
      modules: Map.new(reach.mods, fn {parts, _} -> {Enum.join(parts, "."), [{parts, :all}]} end),
      steps: steps(reach.scans, settings, tasks)
    }

    named =
      for {path, scan} <- reach.scans,
          test? <- [Settings.test_tree?(settings, path)],
          app = Settings.app_dir(settings, path),
          {local, refs} <- scan.refs,
          runs? <- [test? or Reach.evaluates?(scan, local)],
          {_, _} = ref <- refs,
          {rule, tos} <-
            [template: template(ref, app, templates)] ++ string(ref, test?, runs?, known),
          to <- tos,
          do: {rule, {path, local}, to}

    staged =
      for {path, scan} <- reach.scans,
          Settings.test_tree?(settings, path),
          {local, refs} <- scan.refs,
          {:step, _step, task} <- refs,
          to <- Map.get(known.tasks, task, []),
          do: {:task, {path, local}, to}

    named ++ staged ++ called(root, for({_, _, {path, :file}} <- named, uniq: true, do: path))
  end

  # The tasks each step of a library's table runs, by the step's name.
  defp steps(scans, settings, tasks) do
    for {path, scan} <- scans,
        not Settings.test_tree?(settings, path),
        {_local, refs} <- scan.refs,
        {:step, step, task} <- refs,
        module = tasks[task],
        reduce: %{},
        do: (steps -> Map.update(steps, step, [{module, :all}], &[{module, :all} | &1]))
  end

  defp string({:run, name}, _test?, _runs?, known), do: [task: Map.get(known.tasks, name, [])]

  defp string({:run_step, names}, _test?, _runs?, known),
    do: [step: names |> String.split(",") |> Enum.flat_map(&Map.get(known.steps, &1, []))]

  defp string({:task, name}, test?, true, known) do
    steps = if test?, do: Map.get(known.steps, name, []), else: []
    [task: Map.get(known.tasks, name, []), step: steps]
  end

  defp string({:string, name}, true, _runs?, known),
    do: [module_name: Map.get(known.modules, name, []), step: Map.get(known.steps, name, [])]

  defp string(_ref, _test?, _runs?, _known), do: []

  # The template files of each app, by their own path and by each directory that holds them.
  defp templates(files, settings) do
    for path <- files,
        String.contains?(path, @templates),
        Path.extname(path) in [".ex", ".exs", ".eex", ".heex"],
        app = Settings.app_dir(settings, path),
        inside = Path.relative_to(path, app),
        String.starts_with?(inside, @templates),
        parts = inside |> String.replace_prefix(@templates, "") |> Path.split(),
        length <- 1..length(parts),
        reduce: %{} do
      acc -> Map.update(acc, {app, Path.join(Enum.take(parts, length))}, [path], &[path | &1])
    end
  end

  defp template({kind, text}, app, templates) when kind in [:lit, :string, :task] do
    name =
      text |> String.replace_prefix("priv/", "") |> String.replace_prefix("templates/", "")

    for path <- Map.get(templates, {app, name}, []), do: {path, :file}
  end

  defp template(_ref, _app, _templates), do: []

  # What the text of a template calls once its tags are filled in.
  defp called(root, templates) do
    for path <- templates,
        text = root |> Path.join(path) |> RawFile.read!(),
        filled = text |> String.replace(~r/<%=.*?%>/s, "x") |> String.replace(~r/<%.*?%>/s, ""),
        {_local, refs} <- Reach.parse(filled, path).refs,
        ref <- refs,
        to <- code(ref),
        uniq: true,
        do: {:template, {path, :file}, to}
  end

  defp code({:call, module, name}), do: [{module, {name, 0}}]
  defp code({:value, module}), do: [{module, :all}]
  defp code({:struct, module}), do: [{module, :body}]
  defp code({:use, module}), do: [{module, :body}, {module, {:__using__, 0}}]
  defp code(_ref), do: []
end
