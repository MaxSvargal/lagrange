defmodule LagrangeMedia.Provider do
  @moduledoc """
  The behaviour every media provider implements (`model-access/FR-045`).

  A request is a map with `:modality`, `:operation` and the provider's own
  fields (`:prompt`, `:inputs`, ...). `opts` carries the credential and the
  HTTP options; a provider reads no application environment. A provider that
  answers at once returns `{:done, result}` from `submit/2`; one that runs a
  job returns `{:job, ref}` and reports through `status/2` or its webhook.

  A result is a map with `:media_type` and `:cost` (the provider's reported
  `LagrangeMedia.Cost`, or `nil`), and what `fetch_result/2` needs to stream it.
  A transcription result carries `:words`, each `%{word:, start:, end:}` in
  seconds.
  """
  @moduledoc tier: :extension

  alias LagrangeMedia.Cost

  @type modality :: :image | :video | :speech | :avatar | :transcription
  @type operation :: :generate | :remove_background | :transcribe
  @type request :: %{required(:modality) => modality(), required(:operation) => operation()}
  @type ref :: String.t()
  @type result :: %{required(:media_type) => String.t(), required(:cost) => Cost.t() | nil}
  @type status :: :running | {:done, result()} | {:failed, term()}
  @type event :: %{ref: ref(), status: status()}
  @type headers :: [{String.t(), String.t()}]
  @type level :: :provided | :self_reported | :not_provided

  @modalities [:image, :video, :speech, :avatar, :transcription]

  @callback id() :: String.t()
  @callback operations() :: %{modality() => [operation()]}
  @callback estimate(request(), keyword()) :: {:ok, Cost.t()} | {:error, term()}
  @callback submit(request(), keyword()) ::
              {:ok, {:job, ref()}} | {:ok, {:done, result()}} | {:error, term()}
  @callback status(ref(), keyword()) :: {:ok, status()} | {:error, term()}
  @callback cancel(ref(), keyword()) :: :ok | {:error, term()}
  @callback verify_webhook(raw_body :: binary(), headers(), keyword()) ::
              :ok | {:error, :unverified}
  @callback parse_webhook(payload :: map(), keyword()) :: {:ok, event()} | {:error, term()}
  @callback fetch_result(result(), keyword()) :: {:ok, Enumerable.t()} | {:error, term()}
  @doc "What the provider's API reports: `per_call_tracing`, `consumption_measurement`, `cost_basis`."
  @callback guarantees() :: %{atom() => {level(), String.t()}}

  @doc "Every modality a provider may serve."
  @spec modalities() :: [modality()]
  def modalities, do: @modalities

  @doc "Whether `provider` declares `operation` on `modality`."
  @spec offers?(module(), modality(), operation()) :: boolean()
  def offers?(provider, modality, operation),
    do: operation in Map.get(provider.operations(), modality, [])

  @doc "Submits `request` to `provider`, refusing an operation it does not declare before sending."
  @spec submit(module(), request(), keyword()) ::
          {:ok, {:job, ref()}} | {:ok, {:done, result()}} | {:error, term()}
  def submit(provider, %{modality: modality, operation: operation} = request, opts) do
    if offers?(provider, modality, operation),
      do: provider.submit(request, opts),
      else: {:error, {:unsupported, modality, operation}}
  end
end
