defmodule Ops.JourneyActs do
  @moduledoc """
  A smoke journey runs in a browser only for what needs one
  (`verification/FR-062`). Every smoke journey holds a step that needs a
  browser, and every client hook the build registers is named by a browser
  step's `hooks:`, except the hooks `apps/axonn_web/test/journey_hooks.uncovered`
  records. That file only shrinks: a hook it lists that a browser step now names,
  or that is no longer registered, is reported. Reads source and the colocated
  hook manifest.
  """

  @root Path.expand("../..", __DIR__)
  @tests "apps/axonn_web/test/axonn_web/{browser,journeys}/**/*_test.exs"
  @baseline "apps/axonn_web/test/journey_hooks.uncovered"
  @manifests (for env <- ~w(test dev) do
                for app <- ~w(axonn_web lagrange_web_kit),
                    do: "_build/#{env}/phoenix-colocated/#{app}/index.js"
              end)
  @verbs [:given, :actor, :visit, :fill, :press, :answer, :expect, :act]

  @type act :: %{
          file: Path.t(),
          line: pos_integer() | nil,
          journey: atom(),
          smoke: boolean(),
          verb: atom(),
          act: {module() | nil, atom()} | nil,
          needs: :browser | :live,
          hooks: [String.t()],
          scenario: String.t() | nil
        }
  @type finding :: %{file: Path.t(), line: pos_integer() | nil, detail: String.t()}

  @doc """
  The findings for `opts`: `files:` the journey files, `hooks:` the registered hooks
  and `uncovered:` the hooks allowed to stay unnamed. With no `files:` it reads
  the tree, its manifest and its baseline file.
  """
  @spec findings(keyword()) :: [finding()]
  def findings(opts) do
    files = Keyword.get_lazy(opts, :files, fn -> journey_files(@root) end)
    tree? = !Keyword.has_key?(opts, :hooks)
    hooks = Keyword.get_lazy(opts, :hooks, fn -> registered_hooks(@root) end)

    uncovered =
      Keyword.get_lazy(opts, :uncovered, fn -> if tree?, do: baseline(@root), else: [] end)

    steps = steps(files)

    missing =
      steps
      |> Enum.filter(& &1.smoke)
      |> Enum.group_by(&{&1.file, &1.journey})
      |> Enum.reject(fn {_key, steps} -> Enum.any?(steps, &(&1.needs == :browser)) end)
      |> Enum.map(fn {{file, journey}, [first | _]} ->
        %{
          file: file,
          line: first.line,
          detail:
            "journey #{inspect(journey)}: no act needs a browser; give the one that does " <>
              "`needs: :browser`, or move the journey to the LiveView tests"
        }
      end)

    named =
      for %{needs: :browser, hooks: hooks} <- steps, hook <- hooks, into: MapSet.new(), do: hook

    unnamed =
      for hook <- hooks, hook not in uncovered, !MapSet.member?(named, hook) do
        %{
          file: nil,
          line: nil,
          detail:
            "hook #{hook} is named by no browser act; add `hooks: [\"#{hook}\"]` to the act " <>
              "that drives it"
        }
      end

    stale =
      if tree? and hooks != [] do
        for hook <- uncovered, MapSet.member?(named, hook) or hook not in hooks do
          %{
            file: Path.join(@root, @baseline),
            line: nil,
            detail:
              "#{hook} is listed as uncovered but a browser act names it or it is gone; remove it"
          }
        end
      else
        []
      end

    missing ++ unnamed ++ stale
  end

  @doc "Every journey step in `files`, with what it needs and the hooks it names."
  @spec acts([Path.t()]) :: [act()]
  def acts(files), do: files |> steps() |> Enum.filter(&(&1.verb == :act))

  @doc "The client hooks the build registered, from the colocated hook manifests under `root`."
  @spec registered_hooks(Path.t()) :: [String.t()]
  def registered_hooks(root) do
    @manifests
    |> Enum.map(fn manifests ->
      manifests
      |> Enum.map(&Path.join(root, &1))
      |> Enum.filter(&File.exists?/1)
      |> Enum.flat_map(&manifest_hooks/1)
    end)
    |> Enum.max_by(&length/1, fn -> [] end)
    |> Enum.sort()
  end

  @doc "The journey test files under `root`."
  @spec journey_files(Path.t()) :: [Path.t()]
  def journey_files(root) do
    root |> Path.join(@tests) |> Path.wildcard() |> Enum.sort()
  end

  @doc "The report lines for the tree."
  @spec main([String.t()]) :: [String.t()]
  def main(_argv) do
    for finding <- findings([]) do
      where =
        case finding do
          %{file: nil} -> ""
          %{file: file, line: nil} -> Path.relative_to(file, @root) <> " "
          %{file: file, line: line} -> "#{Path.relative_to(file, @root)}:#{line} "
        end

      "  " <> where <> finding.detail
    end
  end

  defp manifest_hooks(path) do
    ~r/imp_\w+\["([^"]+)"\]\s*=/
    |> Regex.scan(File.read!(path))
    |> Enum.map(&Enum.at(&1, 1))
  end

  defp baseline(root) do
    path = Path.join(root, @baseline)

    if File.exists?(path) do
      path
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.reject(&String.starts_with?(&1, "#"))
      |> Enum.map(&String.trim/1)
    else
      []
    end
  end

  defp steps(files) do
    for file <- files,
        {:ok, ast} <- [Code.string_to_quoted(File.read!(file), file: file, columns: false)],
        journey <- journeys(ast),
        step <- journey_steps(file, journey),
        do: step
  end

  defp journeys(ast) do
    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {:journey, meta, [name | rest]} = node, acc when is_atom(name) ->
          case Enum.reverse(rest) do
            [[do: body] | before] ->
              {node, [{name, meta[:line], options(before), body} | acc]}

            [[{:do, _} | _] = block | before] ->
              {node, [{name, meta[:line], options(before), block[:do]} | acc]}

            _ ->
              {node, acc}
          end

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  defp options([opts | _]) when is_list(opts), do: opts
  defp options(_), do: []

  defp journey_steps(file, {name, _line, opts, body}) do
    smoke = Keyword.get(opts, :smoke) == true

    body
    |> block()
    |> Enum.flat_map(fn
      {verb, meta, args} when verb in @verbs and is_list(args) ->
        [step(file, name, smoke, verb, meta[:line], args)]

      _ ->
        []
    end)
  end

  defp block({:__block__, _, steps}), do: steps
  defp block(nil), do: []
  defp block(step), do: [step]

  defp step(file, journey, smoke, verb, line, args) do
    meta = meta(args)

    %{
      file: file,
      line: line,
      journey: journey,
      smoke: smoke,
      verb: verb,
      act: act_target(verb, args),
      needs: Keyword.get(meta, :needs, if(verb == :act, do: :browser, else: :live)),
      hooks: meta |> Keyword.get(:hooks, []) |> Enum.filter(&is_binary/1),
      scenario: Keyword.get(meta, :scenario)
    }
  end

  defp meta(args) do
    case List.last(args) do
      [{key, _} | _] = opts when is_atom(key) -> if Keyword.keyword?(opts), do: opts, else: []
      _ -> []
    end
  end

  defp act_target(:act, [{{:__aliases__, _, parts}, name} | _]) when is_atom(name),
    do: {Module.concat(parts), name}

  defp act_target(:act, [name | _]) when is_atom(name), do: {nil, name}
  defp act_target(_verb, _args), do: nil
end
