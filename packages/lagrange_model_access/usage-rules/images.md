# Images

`Lagrange.ModelAccess.Images` is the one way to make an image. It resolves the
tenant's `image.generate` profile, fits size and aspect, calls the provider,
meters the call and stores the image as the project's asset.

## Configure the provider

```elixir
config :lagrange_model_access, Lagrange.ModelAccess.Images.Gemini,
  api_key: System.get_env("GEMINI_API_KEY")
```

- Put this in `config/runtime.exs`. Without a key, `Images.configured?/0` is
  `false` and every call answers `{:error, :not_configured}`.
- `Lagrange.ModelAccess.Media` is the only module that calls a media provider;
  `Images.Gemini` binds `LagrangeMedia.Providers.Gemini` to its credential.
  Never call a provider, or any media API, directly: the call would be
  neither metered nor stored.
- The image provider is a platform tool, not an agent backend. Never use it
  to run a model conversation.

## Generate, edit or batch

```elixir
alias Lagrange.ModelAccess.Images

opts = [tenant_id: tenant_id, project_id: project_id, aspect: "16:9"]

case Images.generate("A lighthouse at dusk", opts) do
  {:ok, %{asset: asset, notes: notes}} -> {:ok, asset, notes}
  {:error, {:declined, reason}} -> {:declined, reason}
  {:error, reason} -> {:error, reason}
end

{:ok, _result} = Images.edit(asset, "Make it night", opts)
```

- `:tenant_id` and `:project_id` are required. `:run_id` and `:stage`
  attribute the call; `:objects` passes options to `Lagrange.Storage.Objects`.
- `:size` and `:aspect` are requests. The tenant's profile decides what is
  made, and `notes` says what changed. Show the notes; never fail over them.
- Ask `Images.choices(tenant_id)` for the sizes and aspects to offer.
- `{:declined, reason}` is the provider refusing the prompt. Show it to the
  person as a reason to rephrase, not as an error.
- `edit/3` takes a stored asset, which the new asset names as its origin,
  or `{media_type, bytes}`.

## Batches outlive the caller

```elixir
{:ok, batch} = Images.batch("A lighthouse at dusk", 4, opts)
Phoenix.PubSub.subscribe(Lagrange.ModelAccess.Config.pubsub(), Images.topic(tenant_id, project_id))
```

- Each slot arrives on its own as
  `{:image_generated, batch_id, slot, outcome}`, with `outcome` one of
  `{:ready, asset_id}`, `{:declined, reason}` or `{:failed, reason}`.
- `count` is 1 to 4.
- After a reconnect, read `Images.running_batches(project_id)` instead of
  keeping batch state in the process.

## Video, speech, avatars and transcription

```elixir
alias Lagrange.ModelAccess.Media

Media.available?(:video) || Media.sentence(:video)

case Media.request(:video, %{prompt: "A lighthouse at dusk", seconds: 6}, tenant_id: tenant_id, project_id: project_id) do
  {:ok, %{asset: asset}} -> {:ok, asset}
  {:ok, {:submitted, job}} -> {:waiting, job.id}
  {:error, reason} -> {:error, reason}
end
```

- Route a modality with `config :lagrange_model_access, Lagrange.ModelAccess.Media, routes: %{video: {Provider, opts}}`;
  an unrouted modality is absent: `Media.tools/0` leaves its tool out.
- Pass `run:` and `stage:` from a run: the estimate is reserved first and settled from the provider's count.
- A submitted job ends through its provider's webhook (`media_<provider>`) or the poller; the run gets the `:job` signal.

## Choose a provider by the request's data

```elixir
config :lagrange_model_access, Lagrange.ModelAccess.Media,
  routes: %{video: [{EuProvider, eu_opts}, {UsProvider, us_opts}]},
  filter: MyProduct.MediaFilter

defmodule MyProduct.MediaFilter do
  @behaviour Lagrange.ModelAccess.Media.Filter

  @personal_ok Application.compile_env(:my_product, :personal_media_providers, [])

  @impl true
  def permit?(provider_id, %{data_class: :personal}), do: provider_id in @personal_ok
  def permit?(_provider_id, _facts), do: true
end

Media.request(:video, %{prompt: "A portrait"}, tenant_id: tenant_id, data_class: :personal)
```

- A route lists providers in order of preference; the first the filter allows takes the request.
  None allowed reads as an unconfigured modality, and nothing is sent.
- `permit?/2` answers from memory: it runs before every request. A raise refuses.
- At boot and for `Media.tools/0` the facts hold only `:modality`; a provider refused there warns at boot.
- Inputs reach a provider as URLs under an opaque key; the store needs a lifecycle rule expiring
  `Lagrange.ModelAccess.ProviderInputs.outbound_prefix/0` within a day.
