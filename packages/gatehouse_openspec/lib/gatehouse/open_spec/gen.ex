defmodule Gatehouse.OpenSpec.Gen do
  @moduledoc """
  The writer behind the `mix lagrange.gen.*` generators
  (`verification/FR-9102`): a shape module plans files, the ids they need
  and what is left to write; this module draws the ids from
  `Gatehouse.OpenSpec.IdNext`, refuses to overwrite any file, writes the
  files and returns the report. Every test stub it writes fails until its
  body is written.
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.IdNext

  @shapes %{
    "change" => Gatehouse.OpenSpec.Gen.Change,
    "source_rule" => Gatehouse.OpenSpec.Gen.SourceRule,
    "steward_rule" => Gatehouse.OpenSpec.Gen.StewardRule,
    "loop_host_task" => Gatehouse.OpenSpec.Gen.LoopHostTask,
    "gate_entry" => Gatehouse.OpenSpec.Gen.GateEntry
  }

  @type plan :: %{
          files: [{Path.t(), String.t()}],
          left: [String.t()],
          spec: {String.t(), String.t()} | nil
        }

  @doc "The shape names, sorted."
  @spec shapes() :: [String.t()]
  def shapes, do: @shapes |> Map.keys() |> Enum.sort()

  @doc """
  Generates `shape` named `name` under `opts[:root]`. Options of every shape:
  `:root`, `:ids` (a map of capability to ids, for tests; otherwise
  `IdNext.reserve/4`), `:today`. Returns `{:ok, %{written: paths, ids: ids,
  left: lines}}` or `{:error, message}`; on an error nothing was written.
  """
  @spec run(String.t(), String.t(), keyword()) :: {:ok, map()} | {:error, String.t()}
  def run(shape, name, opts) do
    with {:ok, mod} <- Map.fetch(@shapes, shape) |> or_error("no shape #{shape}"),
         :ok <- valid_name(mod, name),
         root = Keyword.fetch!(opts, :root),
         {:ok, plan, ids} <- mod.plan(name, Keyword.put_new(opts, :today, Date.utc_today())),
         :ok <- no_clobber(root, plan.files) do
      files = plan.files ++ spec_files(plan, root)

      Enum.each(files, fn {rel, body} ->
        File.mkdir_p!(Path.dirname(Path.join(root, rel)))
        File.write!(Path.join(root, rel), body)
      end)

      {:ok, %{written: Enum.map(files, &elem(&1, 0)), ids: ids, left: plan.left}}
    end
  end

  @doc "`n` ids of `capability`: from `opts[:ids]` when given, else reserved from the repository."
  @spec ids(String.t(), pos_integer(), keyword()) :: {:ok, [String.t()]} | {:error, String.t()}
  def ids(capability, n, opts) do
    case opts[:ids] do
      nil ->
        root = Keyword.fetch!(opts, :root)
        IdNext.reserve(capability, n, root, Gatehouse.OpenSpec.settings(root)[:root])

      map ->
        {:ok, map |> Map.fetch!(capability) |> Enum.take(n)}
    end
  end

  @doc "snake_case of a name given with dashes or spaces."
  @spec snake(String.t()) :: String.t()
  def snake(name),
    do: name |> String.downcase() |> String.replace(~r/[^a-z0-9]+/, "_") |> String.trim("_")

  @doc "kebab-case of a name."
  @spec kebab(String.t()) :: String.t()
  def kebab(name), do: name |> snake() |> String.replace("_", "-")

  @doc "CamelCase module segment of a name."
  @spec camel(String.t()) :: String.t()
  def camel(name), do: name |> snake() |> String.split("_") |> Enum.map_join(&String.capitalize/1)

  @doc "A requirement block with one scenario, ids filled."
  @spec requirement(String.t(), String.t(), String.t()) :: String.t()
  def requirement(id, title, shall) do
    """
    ### Requirement: `#{id}` - #{title}

    #{shall}

    #### Scenario: #{title} {##{id}/S1}
    - **GIVEN** (write the state)
    - **WHEN** (write the action)
    - **THEN** (write the observable result)
    """
  end

  @doc "Runs `shape` from command-line `argv` and prints the report; raises on an error."
  @spec cli(String.t(), [String.t()]) :: :ok
  def cli(shape, argv) do
    {opts, args, _} =
      OptionParser.parse(argv,
        strict: [
          change: :string,
          capability: :string,
          requirements: :integer,
          test: :string,
          app: :string,
          level: :string,
          stream: :string,
          action: :string
        ]
      )

    name =
      case args do
        [name] ->
          name

        _ ->
          Mix.raise(
            "usage: mix lagrange.gen.#{shape} NAME [--change CHANGE] (shape options: see mix help)"
          )
      end

    case run(shape, name, [root: Gatehouse.Config.root()] ++ opts) do
      {:ok, %{written: written, ids: ids, left: left}} ->
        Mix.shell().info("ids: " <> Enum.join(ids, " "))
        Enum.each(written, &Mix.shell().info("wrote " <> &1))
        Mix.shell().info("left to write:")
        Enum.each(left, &Mix.shell().info("  - " <> &1))

      {:error, message} ->
        Mix.raise("lagrange.gen.#{shape}: " <> message)
    end
  end

  defp spec_files(%{spec: nil}, _root), do: []

  defp spec_files(%{spec: {rel, block}}, root) do
    path = Path.join(root, rel)

    if File.exists?(path),
      do: [{rel, File.read!(path) <> "\n" <> block}],
      else: [{rel, "## ADDED Requirements\n\n" <> block}]
  end

  defp valid_name(mod, name) do
    if Regex.match?(~r/^[A-Za-z][A-Za-z0-9_ -]*$/, name),
      do: :ok,
      else:
        {:error,
         "#{inspect(mod)}: #{inspect(name)} is not a name of letters, digits, dashes and underscores"}
  end

  defp no_clobber(root, files) do
    case Enum.find(files, fn {rel, _} -> File.exists?(Path.join(root, rel)) end) do
      nil -> :ok
      {rel, _} -> {:error, "#{rel} exists; nothing written"}
    end
  end

  defp or_error({:ok, v}, _), do: {:ok, v}
  defp or_error(:error, message), do: {:error, message}
end
