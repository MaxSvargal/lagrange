defmodule Lagrange.ModelAccess.Images do
  @moduledoc """
  The seam every generated image passes through (`model-access/FR-036`):
  resolve the tenant's `image.generate` profile, fit the size and the aspect
  to it, ask `Lagrange.ModelAccess.Media` (`model-access/FR-046`), meter the call
  (`metering/FR-027`) and keep the image as the project's asset
  (`assets/FR-011`).

  Options for `generate/2` and `edit/3`:

    * `:tenant_id`, `:project_id` (required);
    * `:run_id`, `:stage` -- attribution of the call;
    * `:size`, `:aspect` -- what the caller asks for; the profile decides
      what is made;
    * `:objects` -- options for `Lagrange.Storage.Objects`.
  """
  @moduledoc tier: :public

  require Logger

  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Loader
  alias Lagrange.Assets
  alias Lagrange.Slug
  alias Lagrange.ModelAccess.Images.Gemini
  alias Lagrange.ModelAccess.ImageModel

  @subject "image.generate"

  @type error :: Gemini.error()

  @type result :: %{
          asset: Ash.Resource.Record.t(),
          bytes: binary(),
          media_type: String.t(),
          model: String.t(),
          size: String.t(),
          aspect: String.t(),
          notes: [String.t()]
        }

  @doc "Whether images can be generated on this platform."
  @spec configured?() :: boolean()
  def configured?, do: Lagrange.ModelAccess.Media.available?(:image)

  @doc "Makes one image from `prompt`."
  @spec generate(String.t(), keyword()) :: {:ok, result()} | {:error, error()}
  def generate(prompt, opts) when is_binary(prompt), do: make(prompt, nil, opts)

  @doc """
  Makes one image from `prompt` and `source`: a stored asset, which the new
  asset names as its origin, or `{media_type, bytes}`.
  """
  @spec edit(Ash.Resource.Record.t() | {String.t(), binary()}, String.t(), keyword()) ::
          {:ok, result()} | {:error, error()}
  def edit(source, prompt, opts) when is_binary(prompt), do: make(prompt, source, opts)

  @doc "Starts `count` images from one prompt, each arriving on its own (`Lagrange.ModelAccess.Images.Batch`)."
  @spec batch(String.t(), pos_integer(), keyword()) ::
          {:ok, Lagrange.ModelAccess.Images.Batch.t()} | {:error, term()}
  defdelegate batch(prompt, count, opts), to: Lagrange.ModelAccess.Images.Batch, as: :start

  @doc "The image batches of `project_id` still running."
  @spec running_batches(Ash.UUID.t()) :: [Lagrange.ModelAccess.Images.Batch.t()]
  defdelegate running_batches(project_id), to: Lagrange.ModelAccess.Images.Batch, as: :running

  @doc "Where a project's batch results are broadcast, under its tenant."
  @spec topic(Ash.UUID.t(), Ash.UUID.t()) :: String.t()
  defdelegate topic(tenant_id, project_id), to: Lagrange.ModelAccess.Images.Batch

  @doc """
  What a person may ask of the image model for `tenant_id`: the model, the
  aspects it makes and the sizes the profile allows, with the defaults.
  The tenant may be given as its id or as the loaded tenant, which is read no more.
  """
  @spec choices(Ash.UUID.t() | struct()) :: %{
          configured?: boolean(),
          model: String.t() | nil,
          aspects: [String.t()],
          sizes: [String.t()],
          aspect: String.t(),
          size: String.t() | nil
        }
  def choices(tenant) do
    settings = settings(tenant)

    sizes =
      case model(settings["model"]) do
        {:ok, model} -> allowed(settings, model)
        {:error, _reason} -> []
      end

    %{
      configured?: configured?() and sizes != [],
      model: settings["model"],
      aspects: Gemini.aspects(),
      sizes: sizes,
      aspect: settings["default_aspect"] || "1:1",
      size:
        if(settings["default_size"] in sizes,
          do: settings["default_size"],
          else: List.first(sizes)
        )
    }
  end

  @doc "The `image.generate` settings in force for `tenant_id`."
  @spec settings(Ash.UUID.t() | struct() | nil) :: map()
  def settings(%{__struct__: _, id: id, plan: plan}) do
    Profiles.resolve(@subject, Loader.context(%{tenant_id: id, plan: plan}, @subject)).profile.image
  end

  def settings(tenant_id) do
    Profiles.resolve(@subject, Loader.context(%{tenant_id: tenant_id}, @subject)).profile.image
  end

  defp make(prompt, source, opts) do
    tenant_id = Keyword.fetch!(opts, :tenant_id)

    with :ok <- configured(),
         settings = settings(tenant_id),
         {:ok, model} <- model(settings["model"]),
         {:ok, source_bytes, derived_from_id} <- source(source, opts),
         {size, size_note} = size(Keyword.get(opts, :size), settings, model),
         {aspect, aspect_note} = aspect(Keyword.get(opts, :aspect), settings),
         request = %{
           model: model.model,
           prompt: prompt,
           size: size,
           aspect: aspect,
           source: source_bytes
         },
         {:ok, %{result: reply}} <-
           Lagrange.ModelAccess.Media.request(:image, request,
             tenant_id: tenant_id,
             project_id: opts[:project_id],
             finish: false
           ) do
      :ok = Lagrange.ModelAccess.Consumption.record_image(attribution(opts), reply, model)
      notes = Enum.reject([size_note, aspect_note], &is_nil/1)
      kept(store(prompt, reply, model, derived_from_id, opts), reply, request, notes)
    end
  end

  defp kept({:ok, asset}, reply, request, notes) do
    {:ok,
     %{
       asset: asset,
       bytes: reply.bytes,
       media_type: asset.media_type,
       model: request.model,
       size: request.size,
       aspect: request.aspect,
       notes: notes
     }}
  end

  defp kept({:error, reason}, _reply, _request, _notes) do
    Logger.warning("image generation: the image was not kept: #{inspect(reason)}")
    {:error, {:unusable, unkept(reason)}}
  end

  defp configured, do: if(configured?(), do: :ok, else: {:error, :not_configured})

  defp model(name) do
    case Lagrange.ModelAccess.current_image_models(
           authorize?: false,
           query: [filter: [model: name, enabled: true], limit: 1]
         ) do
      {:ok, [model]} -> {:ok, model}
      _none -> {:error, {:unusable, "image model #{inspect(name)} is not offered"}}
    end
  end

  defp source(nil, _opts), do: {:ok, nil, nil}

  defp source({media_type, bytes}, _opts) when is_binary(media_type) and is_binary(bytes),
    do: {:ok, {media_type, bytes}, nil}

  defp source(%{id: id, media_type: media_type} = asset, opts) do
    case Assets.read_asset(asset, Keyword.get(opts, :objects, [])) do
      {:ok, %{body: bytes}} -> {:ok, {media_type, bytes}, id}
      {:error, _reason} -> {:error, {:unusable, "the image to edit could not be read"}}
    end
  end

  defp size(requested, settings, model) do
    allowed = allowed(settings, model)
    asked = requested || settings["default_size"] || "1K"

    made =
      if asked in allowed,
        do: asked,
        else: allowed |> Enum.filter(&(rank(&1) <= rank(asked))) |> List.last() || hd(allowed)

    note =
      if requested && made != requested,
        do: "Asked for #{requested}; made at #{made}, the largest size allowed here (lowered)."

    {made, note}
  end

  defp allowed(settings, model) do
    supported = model.sizes |> Enum.map(&to_string/1) |> Enum.sort_by(&rank/1)
    max = rank(settings["max_size"] || "4K")

    case Enum.filter(supported, &(rank(&1) <= max)) do
      [] -> Enum.take(supported, 1)
      allowed -> allowed
    end
  end

  defp rank(size) do
    Enum.find_index(ImageModel.sizes(), &(to_string(&1) == to_string(size))) || 99
  end

  defp aspect(requested, settings) do
    asked = requested || settings["default_aspect"] || "1:1"

    case ratio(asked) do
      nil ->
        fallback = settings["default_aspect"] || "1:1"
        {fallback, "#{inspect(asked)} is not a ratio; made at #{fallback}."}

      value ->
        made = Enum.min_by(Gemini.aspects(), &abs(:math.log(ratio(&1) / value)))
        {made, if(made != asked, do: "#{asked} is not offered; made at the nearest, #{made}.")}
    end
  end

  defp ratio(aspect) when is_binary(aspect) do
    with [w, h] <- String.split(aspect, ":"),
         {w, ""} when w > 0 <- Float.parse(w),
         {h, ""} when h > 0 <- Float.parse(h) do
      w / h
    else
      _ -> nil
    end
  end

  defp ratio(_aspect), do: nil

  defp store(prompt, reply, model, derived_from_id, opts) do
    tenant_id = Keyword.fetch!(opts, :tenant_id)

    Assets.store_generated(
      Keyword.fetch!(opts, :project_id),
      filename(prompt),
      reply.bytes,
      [
        scope: [context: %{tenant_id: tenant_id}, tenant: tenant_id],
        prompt: prompt,
        model_ref: model.model,
        derived_from_id: derived_from_id
      ] ++ Keyword.get(opts, :objects, [])
    )
  end

  defp filename(prompt) do
    case prompt |> Slug.hyphenate() |> String.slice(0, 40) |> String.trim("-") do
      "" -> "image"
      slug -> slug
    end
  end

  defp unkept({:unsupported_content, _kind}),
    do: "the provider returned bytes that are not an image the platform keeps"

  defp unkept(_reason), do: "the image could not be stored"

  defp attribution(opts) do
    %{
      tenant_ref: to_string(Keyword.fetch!(opts, :tenant_id)),
      project_ref: opts[:project_id] && to_string(opts[:project_id]),
      run_ref: opts[:run_id] && to_string(opts[:run_id]),
      stage_ref: opts[:stage] && to_string(opts[:stage])
    }
  end
end
