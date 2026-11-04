defmodule Lagrange.Engine.Prompt.Versions do
  @moduledoc """
  The prompt versions a launch reads, parsed once per node: an ETS table keyed by `{subject, version}`. A
  version never changes, so an entry is never invalidated.

  The table is owned by this process, started in the application, so it
  outlives every launch that fills it. A publish puts the version it wrote
  (`put/1`); a launch on another node reads the row once and keeps it.

  `fetch/2` never raises: a version that cannot be read or parsed is
  `{:error, reason}`, and the caller launches on the shipped text and
  records why (`agents/FR-280`).
  """
  @moduledoc tier: :public
  use GenServer

  alias Lagrange.Engine.Prompt.Template

  @table __MODULE__

  defmodule Loaded do
    @moduledoc "One parsed prompt version: its identity and each call's template."
    @moduledoc tier: :internal
    @enforce_keys [:subject, :version, :identity, :templates, :sources]
    defstruct [:subject, :version, :identity, :templates, :sources, :tuned_for]

    @type t :: %__MODULE__{
            subject: String.t(),
            version: pos_integer(),
            identity: String.t() | nil,
            templates: %{String.t() => Template.t()},
            sources: %{String.t() => String.t()},
            tuned_for: atom() | nil
          }
  end

  @doc false
  def start_link(_opts), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @impl true
  def init(nil) do
    :ets.new(@table, [:named_table, :public, :set, read_concurrency: true])
    {:ok, nil}
  end

  @doc """
  Version `version` of `subject`, parsed: from the table, or read from the
  registry and kept.
  """
  @spec fetch(String.t(), pos_integer()) :: {:ok, Loaded.t()} | {:error, String.t()}
  def fetch(subject, version) when is_binary(subject) and is_integer(version) do
    case lookup({subject, version}) do
      {:ok, loaded} -> {:ok, loaded}
      :miss -> load(subject, version)
    end
  rescue
    error -> {:error, Exception.message(error)}
  end

  def fetch(subject, version),
    do: {:error, "#{inspect(version)} is not a version of #{inspect(subject)}"}

  @doc "Parses a published row and keeps it."
  @spec put(Lagrange.Engine.Prompt.Version.t()) :: {:ok, Loaded.t()} | {:error, String.t()}
  def put(row) do
    with {:ok, loaded} <- parse(row) do
      if cache?() and :ets.whereis(@table) != :undefined,
        do: :ets.insert(@table, {{loaded.subject, loaded.version}, loaded})

      {:ok, loaded}
    end
  end

  defp lookup(key) do
    case cache?() and :ets.whereis(@table) do
      false ->
        :miss

      :undefined ->
        :miss

      _table ->
        case :ets.lookup(@table, key) do
          [{^key, loaded}] -> {:ok, loaded}
          [] -> :miss
        end
    end
  end

  defp missing(subject, version), do: {:error, "#{subject} has no version #{version}"}

  defp cache?, do: Lagrange.Config.get_env(:lagrange_engine, __MODULE__, [])[:cache] != false

  defp load(subject, version) do
    case Lagrange.Engine.prompt_version(subject, version, authorize?: false) do
      {:ok, row} ->
        put(row)

      {:error, %Ash.Error.Invalid{errors: [%Ash.Error.Query.NotFound{}]}} ->
        missing(subject, version)

      {:error, error} ->
        {:error, Exception.message(error)}
    end
  end

  @doc """
  `row` parsed, without keeping it: a published row, or a draft holding
  `subject`, `identity`, `methods` and optionally `version` and `tuned_for`.
  """
  @spec parse(map()) :: {:ok, Loaded.t()} | {:error, String.t()}
  def parse(row) do
    sources = Map.new(row.methods, fn {call, text} -> {to_string(call), text} end)

    templates =
      Enum.reduce_while(sources, %{}, fn {call, text}, acc ->
        case Template.parse(text) do
          {:ok, template} -> {:cont, Map.put(acc, call, template)}
          {:error, reason} -> {:halt, {:error, "the call `#{call}` does not parse: #{reason}"}}
        end
      end)

    case templates do
      {:error, reason} ->
        {:error, reason}

      templates ->
        {:ok,
         %Loaded{
           subject: row.subject,
           version: Map.get(row, :version),
           identity: row.identity,
           templates: templates,
           sources: sources,
           tuned_for: Map.get(row, :tuned_for)
         }}
    end
  end
end
