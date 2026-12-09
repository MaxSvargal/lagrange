defmodule Gatehouse.OpenSpec.CaughtBy do
  @moduledoc """
  The fault plan of a ticked task must point at an assertion
  (`verification/FR-9149`): no `Fault-injection:` path under `test/`, and
  each `Caught-by:` line that names a scenario id points at a test tagged
  with it whose body asserts, directly or through a helper of the same file
  or of a `test/support` module named `*Assertions` or `*Case`.
  """

  @assertions ~w(assert refute assert_raise assert_receive assert_received)a
  @scenario ~r{[a-z][\w-]*/FR-\d+/S\d+}
  @path ~r/^\s*(?<path>\S+?)(?:\s+--|\s*$)/

  @doc "The problems of the fault plan `notes` of task `key`, each naming the task, the line and the fix."
  @spec problems(String.t(), [String.t()], Path.t()) :: [String.t()]
  def problems(key, notes, root) do
    faults(key, notes) ++ caught(key, notes, root)
  end

  defp faults(key, notes) do
    for note <- notes,
        path <- path_of(note, "Fault-injection:"),
        under_test?(path),
        do:
          "task #{key} `Fault-injection:` #{path} lies under test/ (fault_in_test, verification/FR-9149); break the rule under test in lib, not a test or fixture"
  end

  defp under_test?(path), do: "test" in (path |> Path.split() |> Enum.drop(-1))

  defp caught(key, notes, root) do
    for note <- notes,
        path <- path_of(note, "Caught-by:"),
        [id | _] <- [Regex.run(@scenario, note)],
        File.regular?(Path.join(root, path)),
        problem = problem(path, id, root),
        do:
          "task #{key} `Caught-by:` #{path} #{id}: #{problem} (caught_by_no_assertion, verification/FR-9149); " <>
            "name a test tagged with the scenario whose body asserts the broken rule"
  end

  defp path_of(note, prefix) do
    if String.starts_with?(note, prefix) do
      rest = String.replace_prefix(note, prefix, "")

      case Regex.named_captures(@path, rest) do
        %{"path" => path} -> [path]
        nil -> []
      end
    else
      []
    end
  end

  defp problem(path, id, root) do
    with {:ok, ast} <- parse(Path.join(root, path)),
         [_ | _] = bodies <- tagged_bodies(ast, id) do
      helpers = helpers(ast, support_files(root, path))

      if Enum.any?(bodies, &asserts?(&1, helpers)),
        do: nil,
        else: "the test tagged with the scenario has no assertion"
    else
      :error -> "the file does not parse"
      [] -> "no test in the file is tagged with the scenario"
    end
  end

  defp parse(file) do
    with {:ok, text} <- File.read(file),
         {:ok, ast} <- Code.string_to_quoted(text) do
      {:ok, ast}
    else
      _ -> :error
    end
  end

  defp tagged_bodies(ast, id) do
    {_, found} =
      Macro.prewalk(ast, [], fn
        {:describe, _, [_name, [do: block]]} = node, acc ->
          tags = scenario_tags(block, :describetag)
          {node, if(id in tags, do: tests(block, :all) ++ acc, else: acc)}

        {:defmodule, _, [_, [do: block]]} = node, acc ->
          {node, tests(block, id) ++ acc}

        node, acc ->
          {node, acc}
      end)

    Enum.uniq(found)
  end

  defp tests(block, which) do
    {bodies, _pending} =
      block
      |> statements()
      |> Enum.reduce({[], []}, fn
        {:@, _, [{:tag, _, [kw]}]}, {out, pending} ->
          {out, scenario_ids(kw) ++ pending}

        {:test, _, args}, {out, pending} ->
          hit = which == :all or which in pending
          {if(hit, do: [body(args) | out], else: out), []}

        _other, acc ->
          acc
      end)

    bodies
  end

  defp statements({:__block__, _, list}), do: list
  defp statements(single), do: [single]

  defp scenario_tags(block, kind) do
    for {:@, _, [{^kind, _, [kw]}]} <- statements(block), id <- scenario_ids(kw), do: id
  end

  defp scenario_ids(kw) when is_list(kw),
    do: for({:scenario, id} <- kw, is_binary(id), do: id)

  defp scenario_ids(_other), do: []

  defp body(args) do
    case List.last(args) do
      [{:do, body} | _] -> body
      _ -> nil
    end
  end

  defp support_files(root, path) do
    parts = Path.split(path)

    case Enum.find_index(parts, &(&1 == "test")) do
      nil ->
        []

      i ->
        glob = Path.join(Enum.take(parts, i + 1) ++ ["support", "**", "*.{ex,exs}"])

        root
        |> Gatehouse.SourceRules.listed(glob, excluded: true)
        |> Enum.map(&Path.join(root, &1))
    end
  end

  defp helpers(ast, support) do
    defs =
      collect(ast, fn _ -> true end) ++
        Enum.flat_map(support, fn file ->
          case parse(file) do
            {:ok, sast} -> collect(sast, &support_module?/1)
            :error -> []
          end
        end)

    fixpoint(defs, MapSet.new())
  end

  defp support_module?(name),
    do: String.ends_with?(name, "Assertions") or String.ends_with?(name, "Case")

  defp collect(ast, module_ok?) do
    {_, defs} =
      Macro.prewalk(ast, [], fn
        {:defmodule, _, [{:__aliases__, _, parts}, [do: block]]} = node, acc ->
          name = parts |> List.last() |> to_string()
          {node, if(module_ok?.(name), do: functions(block) ++ acc, else: acc)}

        node, acc ->
          {node, acc}
      end)

    if defs == [], do: functions(ast), else: defs
  end

  defp functions(block) do
    for {kind, _, [head, [do: body]]} <- statements(block),
        kind in [:def, :defp, :defmacro, :defmacrop],
        {name, _, _} <- [strip_guard(head)],
        is_atom(name),
        do: {name, body}
  end

  defp strip_guard({:when, _, [head | _]}), do: head
  defp strip_guard(head), do: head

  defp fixpoint(defs, known) do
    grown =
      for {name, body} <- defs, asserts?(body, known), into: known, do: name

    if MapSet.equal?(grown, known), do: known, else: fixpoint(defs, grown)
  end

  defp asserts?(nil, _helpers), do: false

  defp asserts?(body, helpers) do
    {_, found} =
      Macro.prewalk(body, false, fn
        {name, _, args} = node, acc when is_atom(name) and is_list(args) ->
          {node, acc or name in @assertions or MapSet.member?(helpers, name)}

        {{:., _, [_, name]}, _, args} = node, acc when is_atom(name) and is_list(args) ->
          {node, acc or name in @assertions or MapSet.member?(helpers, name)}

        node, acc ->
          {node, acc}
      end)

    found
  end
end
