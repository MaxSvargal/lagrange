defmodule Lagrange.ModelAccess.Media do
  @moduledoc """
  The one gateway every media request goes through (`model-access/FR-046` to
  `FR-049`): route by modality, refuse an operation the provider does not
  declare, price and reserve, presign inputs, submit, record the job, and
  finish it into an asset, metered and settled.

  `config :lagrange_model_access, Lagrange.ModelAccess.Media`:

    * `:routes` -- `%{modality => binding | [binding]}`, a binding being a
      module with `provider/0`, `opts/0` and `configured?/0`, or
      `{provider, opts}`; a list is an ordered preference (`FR-057`);
    * `:filter` -- a `Lagrange.ModelAccess.Media.Filter` module, asked before
      each request which listed provider may take it;
    * `:rates` -- `%{{provider_id, unit} => usd_per_unit}`;
    * `:latency` -- seconds before an open job is polled (default 120);
    * `:objects` -- options for `Lagrange.Storage.Objects` when no caller gives them.
  """
  @moduledoc tier: :public

  require Logger

  alias Lagrange.Assets
  alias Lagrange.Engine.Budget
  alias Lagrange.ModelAccess.Backend
  alias Lagrange.ModelAccess.MediaJob
  alias LagrangeMedia.Cost
  alias LagrangeMedia.Provider

  @micro 1_000_000
  @left_out [:lagrange, :model_access, :media, :provider_left_out]
  @open [:submitted, :running]
  @tools [
    {"generate_image", :image},
    {"generate_video", :video},
    {"generate_speech", :speech},
    {"generate_avatar", :avatar},
    {"transcribe", :transcription}
  ]

  @type modality :: Provider.modality()

  @doc "Every telemetry event this module emits."
  @spec events() :: [[atom()]]
  def events, do: [@left_out]

  @doc "Whether `modality` has a configured provider."
  @spec available?(modality()) :: boolean()
  def available?(modality), do: availability(modality).available?

  @doc "`modality`'s provider as a `Backend.Availability`, named, before anything is submitted."
  @spec availability(modality()) :: Backend.Availability.t()
  def availability(modality) do
    bindings = route(modality)
    configured = Enum.filter(bindings, &configured?/1)
    facts = facts(modality, nil, nil, nil)

    case {bindings, Enum.find(configured, &permitted?(&1, facts))} do
      {[], _none} ->
        Backend.unavailable(modality, :absent, sentence(modality))

      {_bindings, nil} when configured != [] ->
        Backend.unavailable(modality, :absent, sentence(modality))

      {[first | _], nil} ->
        Backend.unavailable(name(first), :unauthenticated, sentence(modality))

      {_bindings, binding} ->
        Backend.available(name(binding))
    end
  end

  @doc """
  The boot check of `FR-058`: a warning naming each routed provider the
  filter refuses with no tenant and no data class. The release still starts.
  """
  @spec check_filter() :: :ok | {:warn, String.t()}
  def check_filter do
    refused =
      for {modality, bindings} <- routes(),
          binding <- bindings,
          not permitted?(binding, facts(modality, nil, nil, nil)),
          do: "#{provider_id(binding)} for #{modality}"

    case refused do
      [] ->
        :ok

      refused ->
        {:warn,
         "the media filter #{inspect(filter())} refuses #{Enum.join(refused, ", ")} " <>
           "outright; requests skip them"}
    end
  end

  @doc "What a control for an unconfigured `modality` says."
  @spec sentence(modality()) :: String.t()
  def sentence(modality) do
    "#{modality |> to_string() |> String.capitalize()} is not configured on this deployment."
  end

  @doc "The media tools an agent is offered: one per available modality."
  @spec tools() :: [String.t()]
  def tools, do: for({name, modality} <- @tools, available?(modality), do: name)

  @doc "Every configured provider module, once."
  @spec providers() :: [module()]
  def providers do
    routes()
    |> Enum.flat_map(fn {_modality, bindings} -> bindings end)
    |> Enum.map(&(&1 |> resolve() |> elem(0)))
    |> Enum.uniq()
  end

  @doc """
  The provider module whose `id/0` is `id`, with its options, if one is
  routed, whether the filter allows it or not: a webhook for a job already
  submitted still resolves.
  """
  @spec provider(String.t()) :: {module(), keyword()} | nil
  def provider(id) do
    routes()
    |> Enum.flat_map(fn {_modality, bindings} -> bindings end)
    |> Enum.map(&resolve/1)
    |> Enum.find(fn {provider, _opts} -> provider.id() == id end)
  end

  @doc "The backend row `provider`'s calls are recorded under."
  @spec backend(module()) :: atom()
  def backend(LagrangeMedia.Providers.Gemini), do: :image_generation
  def backend(provider), do: :"media_#{provider.id()}"

  @doc """
  Sends one request for `modality`. `request` carries `:operation` (default
  `:generate`, `:transcribe` for transcription), `:inputs` (asset ids, sent
  as presigned URLs) and the provider's fields.

  Options: `:tenant_id` (required), `:project_id`, `:run` and `:stage` (an
  `Engine.Run` and `Engine.Stage`: the estimate is reserved against the
  run), `:scope` (reads `:inputs`), `:finish` (`false` leaves a synchronous
  result to the caller, as `Images` keeps its own metering and asset),
  `:data_class` (read only by the filter, `FR-057`).

  Answers `{:ok, %{job:, result:, asset:}}` for a result at once, and
  `{:ok, {:submitted, job}}` for a job a webhook or the poller finishes.
  """
  @spec request(modality(), map(), keyword()) ::
          {:ok, map()} | {:ok, {:submitted, MediaJob.t()}} | {:error, term()}
  def request(modality, request, opts) do
    operation = Map.get(request, :operation, default_operation(modality))
    request = Map.merge(request, %{modality: modality, operation: operation})
    facts = facts(modality, operation, opts[:tenant_id], opts[:data_class])

    with {:ok, provider, provider_opts} <- routed(modality, facts),
         :ok <- offered(provider, modality, operation),
         {:ok, cost} <- provider.estimate(request, provider_opts),
         estimate = price(provider.id(), cost),
         {:ok, request} <- presign(request, opts),
         :ok <- reserve(opts, estimate),
         {:ok, submitted} <- submit(provider, request, provider_opts, opts, estimate),
         {:ok, job} <- record(provider, request, submitted, estimate, opts) do
      case submitted do
        {:done, result} -> done(job, provider, provider_opts, request, result, opts)
        {:job, _ref} -> {:ok, {:submitted, job}}
      end
    end
  end

  @doc """
  Ends `job` from what its provider reported (`FR-047`): stores a result,
  settles and meters the cost, and signals the run. A job already ended is
  left as it is: `{:ok, :unchanged}`.
  """
  @spec finish(MediaJob.t(), Provider.status()) ::
          {:ok, MediaJob.t() | :unchanged} | {:error, {:transition, term()}}
  def finish(%MediaJob{} = job, :running), do: {:ok, job}

  def finish(%MediaJob{} = job, {:done, result}) do
    {provider, provider_opts} = provider(job.provider)

    with {:ok, asset} <- store(job, provider, provider_opts, %{}, result, []),
         cost = price(job.provider, result.cost),
         {:ok, ended} <- transition(job, :complete, %{cost: cost, asset_id: asset.id}) do
      settle(ended, cost, result.cost)
      signal(ended)
      {:ok, ended}
    else
      :unchanged -> {:ok, :unchanged}
      {:error, {:transition, _error}} = error -> error
      {:error, reason} -> finish(job, {:failed, {:not_stored, reason}})
    end
  end

  def finish(%MediaJob{} = job, {:failed, reason}) do
    charged = charged(reason)
    cost = if charged, do: price(job.provider, charged), else: 0

    case transition(job, :fail, %{cost: cost, reason: reason_text(reason)}) do
      {:ok, ended} ->
        settle(ended, cost, charged)
        signal(ended)
        {:ok, ended}

      :unchanged ->
        {:ok, :unchanged}

      {:error, _error} = error ->
        error
    end
  end

  @doc "Asks each overdue job's provider for its status, and finishes the ended ones."
  @spec poll_overdue() :: :ok
  def poll_overdue do
    for job <- Lagrange.ModelAccess.overdue_media_jobs!(authorize?: false) do
      poll(job)
    end

    :ok
  end

  @doc "Asks `job`'s provider for its status once."
  @spec poll(MediaJob.t()) :: {:ok, MediaJob.t() | :unchanged} | {:error, term()}
  def poll(%MediaJob{} = job) do
    with {provider, provider_opts} <- provider(job.provider) || {:error, :not_configured},
         {:ok, status} <- provider.status(job.job_ref, provider_opts) do
      finish(job, status)
    end
  end

  @doc "A job's integer cost, millionths of a USD, in USD."
  @spec usd(non_neg_integer()) :: Decimal.t()
  def usd(micros), do: Decimal.div(Decimal.new(micros), @micro)

  @doc "`cost` in the platform's units (millionths of a USD) from the rate card; zero when unpriced."
  @spec price(String.t(), Cost.t() | nil) :: non_neg_integer()
  def price(provider_id, %Cost{unit: unit, count: count}) do
    case rate(provider_id, unit) do
      nil ->
        0

      rate ->
        rate
        |> Decimal.mult(count)
        |> Decimal.mult(@micro)
        |> Decimal.round(0, :up)
        |> Decimal.to_integer()
    end
  end

  def price(_provider_id, nil), do: 0

  defp rate(provider_id, unit) do
    case Map.fetch(Keyword.get(config(), :rates, %{}), {provider_id, unit}) do
      {:ok, rate} -> Decimal.new(rate)
      :error -> nil
    end
  end

  defp default_operation(:transcription), do: :transcribe
  defp default_operation(_modality), do: :generate

  defp routed(modality, facts) do
    modality
    |> route()
    |> Enum.filter(&configured?/1)
    |> Enum.find(fn binding ->
      permitted?(binding, facts) or left_out(binding, modality)
    end)
    |> case do
      nil ->
        {:error, :not_configured}

      binding ->
        {provider, provider_opts} = resolve(binding)
        {:ok, provider, provider_opts}
    end
  end

  defp facts(modality, operation, tenant_id, data_class),
    do: %{tenant_id: tenant_id, modality: modality, operation: operation, data_class: data_class}

  defp permitted?(binding, facts) do
    case filter() do
      nil -> true
      filter -> ask(filter, provider_id(binding), facts)
    end
  end

  defp ask(filter, provider_id, facts) do
    filter.permit?(provider_id, facts) == true
  rescue
    _error -> false
  catch
    _kind, _reason -> false
  end

  defp filter, do: Keyword.get(config(), :filter)

  defp left_out(binding, modality) do
    id = provider_id(binding)
    key = {__MODULE__, :left_out, id, modality}

    unless :persistent_term.get(key, false) do
      :persistent_term.put(key, true)

      :telemetry.execute(
        @left_out,
        %{count: 1},
        %{provider: id, modality: modality}
      )

      Logger.warning("media: the filter left #{id} out of #{modality}")
    end

    false
  end

  defp offered(provider, modality, operation) do
    if Provider.offers?(provider, modality, operation),
      do: :ok,
      else: {:error, {:unsupported, modality, operation}}
  end

  defp routes do
    config()
    |> Keyword.get(:routes, %{
      image: Lagrange.ModelAccess.Images.Gemini,
      transcription: Lagrange.ModelAccess.Transcription.OpenAI
    })
    |> Map.new(fn {modality, bindings} -> {modality, List.wrap(bindings)} end)
  end

  defp route(modality), do: Map.get(routes(), modality, [])

  defp resolve({provider, provider_opts}), do: {provider, provider_opts}
  defp resolve(binding), do: {binding.provider(), binding.opts()}

  defp provider_id(binding), do: binding |> resolve() |> elem(0) |> then(& &1.id())

  defp name(binding), do: binding |> resolve() |> elem(0) |> backend()

  defp configured?({_provider, _opts}), do: true
  defp configured?(binding), do: binding.configured?()

  defp presign(%{inputs: [_ | _] = inputs} = request, opts) do
    with {:ok, urls} <-
           Lagrange.ModelAccess.ProviderInputs.urls(inputs,
             scope: Keyword.fetch!(opts, :scope),
             outbound: true,
             objects:
               Keyword.get_lazy(opts, :objects, fn -> Keyword.get(config(), :objects, []) end)
           ) do
      {:ok, request |> Map.delete(:inputs) |> Map.put(:input_urls, Enum.map(urls, & &1.url))}
    end
  end

  defp presign(request, _opts), do: {:ok, request}

  defp reserve(opts, estimate) do
    case {opts[:run], opts[:stage]} do
      {nil, _stage} ->
        :ok

      {run, stage} ->
        case Budget.reserve(run, stage, usd(estimate)) do
          {:ok, _run} -> :ok
          {:parked, limit} -> {:error, {:parked, limit}}
          {:error, _} = error -> error
        end
    end
  end

  defp submit(provider, request, provider_opts, opts, estimate) do
    case Provider.submit(provider, request, provider_opts) do
      {:ok, submitted} ->
        {:ok, submitted}

      {:error, _reason} = error ->
        release(opts, estimate)
        error
    end
  end

  defp release(opts, estimate) do
    if opts[:run], do: Budget.settle(opts[:run], opts[:stage], usd(estimate), Decimal.new(0))
  end

  defp record(provider, request, submitted, estimate, opts) do
    tenant_id = Keyword.fetch!(opts, :tenant_id)

    Lagrange.ModelAccess.submit_media_job(
      %{
        modality: request.modality,
        operation: request.operation,
        provider: provider.id(),
        job_ref: job_ref(submitted),
        estimate: estimate,
        run_id: opts[:run] && opts[:run].id,
        stage: opts[:stage] && opts[:stage].id,
        project_id: opts[:project_id],
        poll_at: DateTime.add(DateTime.utc_now(), Keyword.get(config(), :latency, 120))
      },
      tenant: tenant_id,
      authorize?: false
    )
  end

  defp job_ref({:job, ref}), do: ref
  defp job_ref({:done, _result}), do: nil

  defp done(job, provider, provider_opts, request, result, opts) do
    cost = price(provider.id(), result[:cost])

    if Keyword.get(opts, :finish, true) do
      with {:ok, asset} <- store(job, provider, provider_opts, request, result, opts),
           {:ok, ended} <- transition(job, :complete, %{cost: cost, asset_id: asset.id}) do
        settle(ended, cost, result[:cost])
        {:ok, %{job: ended, result: result, asset: asset}}
      end
    else
      {:ok, ended} = transition(job, :complete, %{cost: cost})
      settle(ended, cost, result[:cost])
      {:ok, %{job: ended, result: result, asset: nil}}
    end
  end

  defp transition(job, action, fields) do
    {reason, fields} = Map.pop(fields, :reason)
    scope = [tenant: job.tenant_id, authorize?: false]

    result =
      case action do
        :complete -> Lagrange.ModelAccess.complete_media_job(job, fields, scope)
        :fail -> Lagrange.ModelAccess.fail_media_job(job, reason, fields, scope)
      end

    with {:error, error} <- result do
      case Ash.get(MediaJob, job.id, scope) do
        {:ok, %MediaJob{status: status}} when status not in @open -> :unchanged
        _open -> {:error, {:transition, error}}
      end
    end
  end

  defp store(job, provider, provider_opts, request, result, opts) do
    project_id = job.project_id || opts[:project_id]
    scope = [tenant: job.tenant_id, context: %{tenant_id: job.tenant_id}, authorize?: false]

    with {:ok, chunks} <- provider.fetch_result(result, provider_opts),
         {:ok, asset} <-
           Assets.reserve_generated_asset(
             "#{job.modality}-#{job.id}#{extension(result.media_type)}",
             result.media_type,
             Map.get(request, :prompt) || "#{job.modality} #{job.operation}",
             provider.id(),
             %{tenant_id: job.tenant_id, project_id: project_id},
             scope
           ),
         {:ok, size, checksum} <- put(asset.key, chunks, result.media_type, opts) do
      Assets.store_asset(asset, size, checksum, scope)
    end
  end

  defp put(key, chunks, media_type, opts) do
    counted = Stream.each(chunks, &Process.put(:media_put, step(Process.get(:media_put), &1)))

    Process.put(:media_put, {0, :crypto.hash_init(:sha256)})

    objects = Keyword.get_lazy(opts, :objects, fn -> Keyword.get(config(), :objects, []) end)

    case Lagrange.Storage.Objects.put_stream(key, counted, media_type, objects) do
      :ok ->
        {size, hash} = Process.delete(:media_put)
        {:ok, size, Base.encode16(:crypto.hash_final(hash), case: :lower)}

      {:error, _} = error ->
        Process.delete(:media_put)
        error
    end
  end

  defp step({size, hash}, chunk), do: {size + byte_size(chunk), :crypto.hash_update(hash, chunk)}

  defp extension("video/mp4"), do: ".mp4"
  defp extension("audio/mpeg"), do: ".mp3"
  defp extension("audio/wav"), do: ".wav"
  defp extension("application/json"), do: ".json"
  defp extension("image/jpeg"), do: ".jpg"
  defp extension("image/" <> kind), do: "." <> kind
  defp extension(_media_type), do: ""

  defp settle(%MediaJob{run_id: nil} = job, cost, reported), do: meter(job, cost, reported)

  defp settle(%MediaJob{} = job, cost, reported) do
    with {:ok, run} <- Ash.get(Lagrange.Engine.Run, job.run_id, authorize?: false),
         {:ok, stage} <- Ash.get(Lagrange.Engine.Stage, job.stage, authorize?: false) do
      Budget.settle(run, stage, usd(job.estimate), usd(cost))
    end

    meter(job, cost, reported)
  end

  defp meter(_job, _cost, nil), do: :ok

  defp meter(%MediaJob{modality: :image, provider: "gemini"}, _cost, _reported), do: :ok

  defp meter(job, cost, %Cost{} = reported) do
    if rate(job.provider, reported.unit) == nil,
      do:
        Logger.warning("media: no rate for #{reported.unit} at #{job.provider}; metered at zero")

    Lagrange.ModelAccess.Consumption.record_media(job, usd(cost), reported)
  end

  defp charged({_reason, %Cost{} = cost}), do: cost
  defp charged(_reason), do: nil

  defp reason_text({reason, %Cost{}}), do: reason_text(reason)
  defp reason_text(reason) when is_atom(reason), do: Atom.to_string(reason)
  defp reason_text(reason) when is_binary(reason), do: reason
  defp reason_text(reason), do: inspect(reason)

  defp signal(%MediaJob{run_id: nil}), do: :ok

  defp signal(%MediaJob{} = job) do
    answer =
      Lagrange.Engine.Flow.signal(
        job.run_id,
        :job,
        %{"job_id" => job.id, "status" => to_string(job.status)},
        authorize?: false
      )

    Lagrange.Engine.Flow.Signals.sent("media job #{job.id}", job.run_id, answer)
  end

  defp config, do: Lagrange.ModelAccess.Config.of(__MODULE__)
end
