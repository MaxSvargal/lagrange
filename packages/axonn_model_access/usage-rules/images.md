# Images

`Axonn.ModelAccess.Images` is the one way to make an image. It resolves the
tenant's `image.generate` profile, fits size and aspect, calls the provider,
meters the call and stores the image as the project's asset.

## Configure the provider

```elixir
config :axonn_model_access, Axonn.ModelAccess.Images.Gemini,
  api_key: System.get_env("GEMINI_API_KEY")
```

- Put this in `config/runtime.exs`. Without a key, `Images.configured?/0` is
  `false` and every call answers `{:error, :not_configured}`.
- `Axonn.ModelAccess.Images.Gemini` is the only module that calls the
  provider. Never call it, or any image API, directly: the call would be
  neither metered nor stored.
- The image provider is a platform tool, not an agent backend. Never use it
  to run a model conversation.

## Generate, edit or batch

```elixir
alias Axonn.ModelAccess.Images

opts = [tenant_id: tenant_id, project_id: project_id, aspect: "16:9"]

case Images.generate("A lighthouse at dusk", opts) do
  {:ok, %{asset: asset, notes: notes}} -> {:ok, asset, notes}
  {:error, {:declined, reason}} -> {:declined, reason}
  {:error, reason} -> {:error, reason}
end

{:ok, _result} = Images.edit(asset, "Make it night", opts)
```

- `:tenant_id` and `:project_id` are required. `:run_id` and `:stage`
  attribute the call; `:objects` passes options to `Axonn.Storage.Objects`.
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
Phoenix.PubSub.subscribe(Axonn.ModelAccess.Config.pubsub(), Images.topic(project_id))
```

- Each slot arrives on its own as
  `{:image_generated, batch_id, slot, outcome}`, with `outcome` one of
  `{:ready, asset_id}`, `{:declined, reason}` or `{:failed, reason}`.
- `count` is 1 to 4.
- After a reconnect, read `Images.running_batches(project_id)` instead of
  keeping batch state in the process.
