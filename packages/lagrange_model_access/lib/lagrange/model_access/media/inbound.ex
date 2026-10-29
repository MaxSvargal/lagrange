defmodule Lagrange.ModelAccess.Media.Inbound do
  @moduledoc """
  A media provider's webhooks as the inbound source `media_<id>`
  (`model-access/FR-047`, `webhooks/FR-004`): the provider verifies the raw
  body first, and a verified event ends its job through
  `Lagrange.ModelAccess.Media.finish/2`, once.

      defmodule MyApp.Media.Inbound.Acme do
        use Lagrange.ModelAccess.Media.Inbound, provider: LagrangeMedia.Providers.Acme
      end

  Declare it with `config :lagrange_platform, Lagrange.Webhooks.Inbound, sources:
  %{"media_acme" => [module: MyApp.Media.Inbound.Acme, secret: ...]}`.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.ModelAccess.Media

  defmacro __using__(opts) do
    provider = Keyword.fetch!(opts, :provider)

    quote do
      @behaviour Lagrange.Webhooks.Inbound

      @impl true
      def available?, do: Lagrange.ModelAccess.Media.Inbound.available?(unquote(provider))

      @impl true
      def verify(raw_body, headers, secret),
        do:
          Lagrange.ModelAccess.Media.Inbound.verify(unquote(provider), raw_body, headers, secret)

      @impl true
      def normalize(payload),
        do: Lagrange.ModelAccess.Media.Inbound.normalize(unquote(provider), payload)

      @impl true
      def idempotency_key(payload),
        do: Lagrange.ModelAccess.Media.Inbound.idempotency_key(unquote(provider), payload)

      @impl true
      def handle(event), do: Lagrange.ModelAccess.Media.Inbound.handle(unquote(provider), event)
    end
  end

  @doc false
  def available?(provider), do: Media.provider(provider.id()) != nil

  @doc false
  def verify(provider, raw_body, headers, secret) do
    case provider.verify_webhook(raw_body, headers, opts(provider, secret)) do
      :ok ->
        :ok

      {:error, _reason} = refused ->
        Logger.warning("media: refused an unverified webhook from #{provider.id()}")
        refused
    end
  end

  @doc false
  def normalize(provider, payload) do
    case provider.parse_webhook(payload, opts(provider, nil)) do
      {:ok, %{ref: ref, status: status}} -> %{ref: ref, status: status}
      {:error, reason} -> %{error: reason}
    end
  end

  @doc false
  def idempotency_key(provider, payload) do
    case normalize(provider, payload) do
      %{ref: ref, status: status} -> "#{ref}:#{tag(status)}"
      %{error: _reason} -> Base.encode16(:crypto.hash(:sha256, Jason.encode!(payload)))
    end
  end

  @doc false
  def handle(provider, %{ref: ref, status: status}) do
    case Lagrange.ModelAccess.media_job_by_ref(provider.id(), ref, authorize?: false) do
      {:ok, %Lagrange.ModelAccess.MediaJob{} = job} ->
        {:ok, _ended} = Media.finish(job, status)
        :ok

      _unknown ->
        :ok
    end
  end

  def handle(provider, %{error: reason}) do
    Logger.warning(
      "media: ignored an unreadable webhook from #{provider.id()}: #{inspect(reason)}"
    )

    :ok
  end

  defp tag(:running), do: "running"
  defp tag({:done, _result}), do: "done"
  defp tag({:failed, _reason}), do: "failed"

  defp opts(provider, secret) do
    {_provider, provider_opts} = Media.provider(provider.id()) || {provider, []}
    if secret, do: Keyword.put(provider_opts, :secret, secret), else: provider_opts
  end
end
