defmodule Lagrange.ModelAccess.Images.Batch do
  @moduledoc """
  Several images from one prompt, each made in its own task. A batch outlives the process that started it: it is
  registered under its project while it runs, and every slot's result is
  broadcast on `topic/2` as `{:image_generated, batch_id, slot, outcome}`.
  """
  @moduledoc tier: :internal

  alias Lagrange.ModelAccess.Images

  @registry __MODULE__.Registry

  @type outcome :: {:ready, Ash.UUID.t()} | {:declined, String.t()} | {:failed, String.t()}

  @type t :: %{
          id: String.t(),
          tenant_id: Ash.UUID.t(),
          project_id: Ash.UUID.t(),
          prompt: String.t(),
          model: String.t() | nil,
          count: pos_integer(),
          source_id: Ash.UUID.t() | nil,
          slots: %{non_neg_integer() => outcome()}
        }

  @spec topic(Ash.UUID.t(), Ash.UUID.t()) :: String.t()
  def topic(tenant_id, project_id), do: "images:#{tenant_id}:#{project_id}"

  @doc """
  Starts `count` images from `prompt`, edits of `opts[:source]` when given.
  Takes `Images.generate/2`'s options.
  """
  @spec start(String.t(), pos_integer(), keyword()) :: {:ok, t()} | {:error, term()}
  def start(prompt, count, opts) when is_binary(prompt) and count in 1..4 do
    tenant_id = Keyword.fetch!(opts, :tenant_id)
    source = opts[:source]

    batch = %{
      id: Ash.UUID.generate(),
      tenant_id: tenant_id,
      project_id: Keyword.fetch!(opts, :project_id),
      prompt: prompt,
      model: Images.settings(tenant_id)["model"],
      count: count,
      source_id: source && source.id,
      slots: %{}
    }

    case Task.Supervisor.start_child(Lagrange.ModelAccess.Config.task_supervisor(), fn ->
           run(batch, opts)
         end) do
      {:ok, _pid} -> {:ok, batch}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "The batches of `project_id` still running, with the slots already settled."
  @spec running(Ash.UUID.t()) :: [t()]
  def running(project_id) do
    Registry.select(@registry, [{{{to_string(project_id), :_}, :_, :"$1"}, [], [:"$1"]}])
  end

  defp run(batch, opts) do
    {:ok, _owner} = Registry.register(@registry, key(batch), batch)

    Lagrange.ModelAccess.Config.task_supervisor()
    |> Task.Supervisor.async_stream_nolink(0..(batch.count - 1), &{&1, make(batch, &1, opts)},
      max_concurrency: batch.count,
      ordered: false,
      timeout: :infinity
    )
    |> Enum.each(fn
      {:ok, {slot, outcome}} -> settle(batch, slot, outcome)
      {:exit, _reason} -> :ok
    end)
  end

  defp make(batch, slot, opts) do
    outcome =
      try do
        result =
          case opts[:source] do
            nil -> Images.generate(batch.prompt, opts)
            source -> Images.edit(source, batch.prompt, opts)
          end

        outcome(result)
      rescue
        error -> {:failed, Exception.message(error)}
      end

    broadcast(batch, slot, outcome)
    outcome
  end

  defp settle(batch, slot, outcome) do
    Registry.update_value(@registry, key(batch), &put_in(&1, [:slots, slot], outcome))
  end

  defp key(batch), do: {to_string(batch.project_id), batch.id}

  defp broadcast(batch, slot, outcome),
    do:
      Phoenix.PubSub.broadcast(
        Lagrange.ModelAccess.Config.pubsub(),
        topic(batch.tenant_id, batch.project_id),
        {:image_generated, batch.id, slot, outcome}
      )

  defp outcome({:ok, %{asset: asset}}), do: {:ready, asset.id}

  defp outcome({:error, {:declined, reason}}),
    do: {:declined, "Declined by the provider (#{reason})."}

  defp outcome({:error, :not_configured}),
    do: {:failed, "Image generation is not available on this deployment."}

  defp outcome({:error, :unreachable}), do: {:failed, "The image service could not be reached."}
  defp outcome({:error, {:unusable, reason}}), do: {:failed, reason}
  defp outcome({:error, reason}), do: {:failed, inspect(reason)}
end
