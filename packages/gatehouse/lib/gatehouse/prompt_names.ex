defmodule Gatehouse.PromptNames do
  @moduledoc """
  every mix task and repository path a shipped prompt names exists (`platform/FR-213`)

  Reads the text the packages ship to a model or to an agent: each package's
  usage rules, its `priv` text, the engine's shipped prompts and the
  installers that write `AGENTS.md`. A task named as `` `mix name` ``, or at
  the start of a line when the name holds a dot, passes when the workspace
  defines it, the root project aliases it, or it is one a product
  conventionally has (`precommit`, `prepush`, `setup`, `assets.setup`,
  `openspec.check`) or gets from a dependency Lagrange adds to it
  (`usage_rules.*`). A backticked path under `packages/`, `docs/` or
  `openspec/` passes when it exists from the root or from its package, or is
  a file gatehouse itself has a product keep. A path holding a placeholder
  (`*`, `<`, `{` or an upper-case segment) is not checked.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding

  @rule "prompt_names"
  @task_prefix "Elixir.Mix.Tasks."

  @paths [
    "packages/*/usage-rules.md",
    "packages/*/usage-rules/**/*.md",
    "packages/*/priv/**/*.{md,yaml,yml,sh,json}",
    "packages/*/lib/**/shipped/*.md",
    "packages/*/lib/mix/tasks/*install*.ex"
  ]

  @product_tasks ~w(precommit prepush setup assets.setup openspec.check usage_rules.sync usage_rules.docs)
  @product_paths ~w(openspec/principles.md openspec/internal-framework-references.ceiling)

  @ticked ~r/`mix ([a-z][\w.]*[\w*])/
  @leading ~r/^\s*(?:\$\s+)?mix ([a-z][\w.]*[\w*])/
  @path ~r/`((?:packages|docs|openspec)\/[^`\s]+)`/

  @impl true
  def findings(root) do
    check(root, Keyword.put_new(Gatehouse.Config.section(:prompt_names, root), :tasks, tasks()))
  end

  # The findings for the project at `root`. Options: `:tasks`, the task
  # names that exist; `:paths`, `:products` and `:allow`, as `.gatehouse.exs`
  # sets them: `prompt_names: [paths: globs, products: names, allow: [{name,
  # reason}]]`. A line that starts by naming one of the `products:` (or "In"
  # before one) describes that product and is skipped. Only a person adds an
  # `allow:` entry, and one without a reason is a finding.
  @doc false
  @spec check(Path.t(), keyword()) :: [Finding.t()]
  def check(root, opts) do
    {allow, malformed} = Enum.split_with(Keyword.get(opts, :allow, []), &valid?/1)
    allowed = MapSet.new(allow, &elem(&1, 0))
    tasks = MapSet.union(MapSet.new(Keyword.get(opts, :tasks, [])), MapSet.new(@product_tasks))
    product = product_line(Keyword.get(opts, :products, []))

    named =
      for rel <-
            Gatehouse.SourceRules.listed(root, Keyword.get(opts, :paths, @paths), excluded: true),
          File.regular?(Path.join(root, rel)),
          {:ok, text} <- [Gatehouse.SourceCache.read(Path.join(root, rel))],
          {line, number} <- Enum.with_index(String.split(text, ~r/(?<=\n)/, trim: true), 1),
          not Regex.match?(product, line),
          {kind, name} <- names(line),
          not MapSet.member?(allowed, name),
          missing?(kind, name, root, rel, tasks),
          do: finding(rel, number, message(kind, name))

    Enum.map(
      malformed,
      &finding(".gatehouse.exs", nil, "allow entry #{inspect(&1)} needs a reason")
    ) ++
      named
  end

  defp names(line) do
    ticked = for [_, name] <- Regex.scan(@ticked, line), do: name
    leading = for [_, name] <- Regex.scan(@leading, line), String.contains?(name, "."), do: name
    paths = for [_, path] <- Regex.scan(@path, line), do: String.trim_trailing(path, ".,:;)")

    Enum.uniq(
      for(name <- ticked ++ leading, not String.contains?(name, "*"), do: {:task, name}) ++
        for(path <- paths, not placeholder?(path), do: {:path, path})
    )
  end

  defp placeholder?(path) do
    String.contains?(path, ["*", "<", "{"]) or
      Enum.any?(Path.split(path), &Regex.match?(~r/^[A-Z][A-Z0-9_]+(\.\w+)?$/, &1))
  end

  defp missing?(:task, name, _root, _rel, tasks), do: not MapSet.member?(tasks, name)

  defp missing?(:path, path, root, rel, _tasks) do
    package = rel |> Path.split() |> Enum.take(2) |> Path.join()

    path not in @product_paths and
      not File.exists?(Path.join(root, path)) and
      not File.exists?(Path.join([root, package, path]))
  end

  defp message(:task, name),
    do:
      "`mix #{name}` is no task of this workspace, no alias of its root and no product convention"

  defp message(:path, path), do: "`#{path}` does not exist"

  defp product_line([]), do: ~r/(?!)/

  defp product_line(products) do
    Regex.compile!("^\\s*(?:[-*>]\\s+)?(?:\\*\\*)?(?:In\\s+)?(?:#{Enum.join(products, "|")})\\b")
  end

  defp valid?({name, reason}) when is_binary(name) and is_binary(reason),
    do: String.trim(reason) != ""

  defp valid?(_entry), do: false

  defp finding(file, line, message),
    do: %Finding{rule: @rule, file: file, line: line, message: message}

  # The names `Mix.Task.load_all/0` with `Mix.Task.all_modules/0` give, and
  # the root's aliases, found without loading a module: a loaded module
  # under `Mix.Tasks` by its exports, any other by the exports of the beam
  # file the code server would load. Loading the 300 task modules asks the
  # code server some 600 times, which under load passes a test's timeout.
  @doc false
  @spec tasks() :: [String.t()]
  def tasks do
    loaded =
      for {module, _} <- :code.all_loaded(),
          String.starts_with?(Atom.to_string(module), @task_prefix),
          into: %{},
          do: {Atom.to_string(module), module}

    # A beam's module is named from its file name, as `Mix.Task.task_name/1`
    # names a module from its alias, without making an atom for it.
    tasks =
      for(
        {_, module} <- loaded,
        function_exported?(module, :run, 1),
        do: Mix.Task.task_name(module)
      ) ++
        for {name, path} <- Gatehouse.CodePath.beams(@task_prefix),
            not Map.has_key?(loaded, name),
            Gatehouse.CodePath.exports?(path, :run, 1),
            do: Mix.Utils.module_name_to_command(String.replace_prefix(name, "Elixir.", ""), 2)

    aliases = for {name, _} <- Mix.Project.config()[:aliases] || [], do: to_string(name)
    tasks ++ aliases
  end
end
