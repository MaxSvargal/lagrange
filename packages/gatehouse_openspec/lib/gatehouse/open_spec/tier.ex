defmodule Gatehouse.OpenSpec.Tier do
  @moduledoc """
  Assigns each open task of a change its `{tier: NAME}` by rule
  (`verification/FR-9145`): `gate` for a `{no-behavior: gate...}` task;
  `deep` for a `critical` change or a task naming a path of
  `openspec/guards.txt`, a scenario of `openspec: [deep_capabilities:]` or a
  field of `openspec: [tenant_fields:]`; `mechanical` for another
  `{no-behavior:}` task or one whose named paths are all docs, seeds,
  config or Markdown; `standard` for a task naming a file and a scenario;
  else `deep`. A rule whose tier `openspec: [tiers:]` does not list is
  passed over. A carried tier stays, except a carried `mechanical` or
  `standard` the `deep` rule raises.
  """
  @moduledoc tier: :public

  alias Gatehouse.Config
  alias Gatehouse.OpenSpec.{Guards, Metadata, Tasks, Tree}

  @type assignment :: %{
          task: String.t(),
          line: pos_integer(),
          tier: String.t(),
          from: String.t() | nil,
          rule: String.t()
        }

  @scenario ~r/\b([a-z0-9-]+)\/FR-\d+\/S\d+\b/
  @light ~w(docs/ priv/repo/seeds config/)

  @doc "The assignments `change`, a `Gatehouse.OpenSpec.Tree` change under `root`, needs."
  @spec assign(Path.t(), Tree.change()) :: [assignment()]
  def assign(root, change) do
    settings = Gatehouse.OpenSpec.settings(root)

    ctx = %{
      tiers: Enum.map(settings[:tiers], &to_string/1),
      critical: Metadata.text(change.metadata, "blast_radius") == "critical",
      guards: Guards.ids(root),
      capabilities: Enum.map(settings[:deep_capabilities], &to_string/1),
      fields: Enum.map(settings[:tenant_fields], &to_string/1)
    }

    for task <- Tasks.parse(change.tasks),
        task.box == :open and is_binary(task.id),
        %{} = a <- [decide(task, ctx)],
        do: Map.merge(a, %{task: task.id, line: task.line})
  end

  @doc "Writes the assignments of `change` into its `tasks.md` and returns them."
  @spec write(Path.t(), Tree.change()) :: [assignment()]
  def write(root, change) do
    path = Path.join(root, change.tasks_path)

    case File.read(path) do
      {:ok, body} -> write(path, body, assign(root, %{change | tasks: body}))
      {:error, _} -> []
    end
  end

  defp write(_path, _body, []), do: []

  defp write(path, body, assignments) do
    at = Map.new(assignments, &{&1.line, &1})

    body
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.map_join("\n", fn {line, n} -> mark(line, at[n]) end)
    |> then(&File.write!(path, &1))

    assignments
  end

  @doc "An assignment as one line."
  @spec describe(String.t(), assignment()) :: String.t()
  def describe(change, %{from: nil} = a), do: "#{change} #{a.task}: #{a.tier} (#{a.rule})"

  def describe(change, a),
    do: "#{change} #{a.task}: #{a.from} raised to #{a.tier} (#{a.rule})"

  defp mark(line, nil), do: line

  defp mark(line, %{from: nil, tier: tier}),
    do: String.trim_trailing(line) <> " {tier: #{tier}}"

  defp mark(line, %{tier: tier}),
    do: Regex.replace(~r/\{tier:[^}]*\}/, line, "{tier: #{tier}}", global: false)

  defp decide(task, ctx) do
    deep = deep_rule(task.text, ctx)

    case task.markers["tier"] do
      nil ->
        rules(task, deep)
        |> Enum.find(fn {tier, _rule} -> tier in ctx.tiers end)
        |> case do
          {tier, rule} -> %{tier: tier, from: nil, rule: rule}
          nil -> nil
        end

      carried when carried in ["mechanical", "standard"] and is_binary(deep) ->
        if "deep" in ctx.tiers, do: %{tier: "deep", from: carried, rule: deep}

      _carried ->
        nil
    end
  end

  defp rules(task, deep) do
    reason = no_behavior(task.text)
    paths = Tasks.paths(task.text)

    [
      String.starts_with?(reason || "", "gate") && {"gate", "gate runs"},
      deep && {"deep", deep},
      is_binary(reason) && {"mechanical", "no behavior"},
      (paths != [] and Enum.all?(paths, &light?/1)) && {"mechanical", "docs, seeds or config"},
      (paths != [] and Regex.match?(@scenario, task.text)) && {"standard", "file and scenario"},
      {"deep", "open task"}
    ]
    |> Enum.filter(& &1)
  end

  @doc false
  @spec scenario?(String.t()) :: boolean()
  def scenario?(text), do: Regex.match?(@scenario, text)

  @doc """
  Whether `text` names a path of `openspec/guards.txt` under `root`, by the
  match the `deep` rule uses (`verification/FR-9145`, `coding-loop/FR-2164`).
  """
  @spec names_guarded?(Path.t(), String.t()) :: boolean()
  def names_guarded?(root, text) do
    guards = Guards.ids(root)
    Enum.any?(Tasks.paths(text), fn p -> Enum.any?(guards, &guarded?(p, &1)) end)
  end

  # The marker's opening in each form a task line may use (`spec-process/FR-006`):
  # `{no-behavior: REASON}`, `{no behavior: ...}`, the Russian equivalent or a word of
  # `openspec: [no_behavior:]` (`verification/FR-12284`). The
  # package's other readers call these two, so a marker inside backticks is
  # quoted, not set, for all of them.
  @no_behavior "\\{(?:no[- ]behavior|\u043d\u0435\u0442 \u043f\u043e\u0432\u0435\u0434\u0435\u043d\u0438\u044f"

  # The marker's trimmed reason; `nil` without one.
  @doc false
  @spec no_behavior(String.t()) :: String.t() | nil
  def no_behavior(text) do
    case Regex.run(~r/#{opening()}([^}]*)\}/u, unquoted(text)) do
      [_, reason] -> String.trim(reason)
      nil -> nil
    end
  end

  # Whether the line opens a marker, closed or not.
  @doc false
  @spec no_behavior_opened?(String.t()) :: boolean()
  def no_behavior_opened?(text), do: Regex.match?(~r/#{opening()}/u, unquoted(text))

  # Cached until `.gatehouse.exs` changes: a reader asks for every task of the tree.
  defp opening do
    root = Config.root()
    stamp = File.stat(Config.path(root), time: :posix)

    case :persistent_term.get({__MODULE__, root}, nil) do
      {^stamp, opening} ->
        opening

      _ ->
        words =
          Enum.map(Gatehouse.OpenSpec.settings(root)[:no_behavior], &("|" <> Regex.escape(&1)))

        opening = "#{@no_behavior}#{words}):"
        :persistent_term.put({__MODULE__, root}, {stamp, opening})
        opening
    end
  end

  defp unquoted(text), do: Regex.replace(~r/`[^`]*`/, text, "")

  defp deep_rule(text, ctx) do
    paths = Tasks.paths(text)
    capabilities = for [_, cap] <- Regex.scan(@scenario, text), do: cap

    cond do
      ctx.critical ->
        "critical"

      Enum.any?(paths, fn p -> Enum.any?(ctx.guards, &guarded?(p, &1)) end) ->
        "guards"

      Enum.any?(capabilities, &(&1 in ctx.capabilities)) ->
        "deep_capabilities"

      Enum.any?(ctx.fields, &Regex.match?(~r/\b#{Regex.escape(&1)}\b/, text)) ->
        "tenant_fields"

      true ->
        nil
    end
  end

  defp guarded?(path, guard),
    do: path == guard or (String.ends_with?(guard, "/") and String.starts_with?(path, guard))

  defp light?(path),
    do: String.ends_with?(path, ".md") or Enum.any?(@light, &String.starts_with?(path, &1))
end
