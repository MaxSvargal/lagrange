defmodule Lagrange.Hosting.AiGateway do
  @moduledoc """
  The one door an application's model calls pass through: it resolves the
  application's `LAGRANGE_AI_TOKEN`, holds the application to its monthly cap
  before the provider is called, calls the provider through
  `Lagrange.ModelAccess.Api.Provider.Anthropic` with the platform's key,
  streams the reply back and records what the provider reported as the
  tenant's consumption as the `:api` backend (`metering/FR-028`, `model-access/FR-052`).
  """
  @moduledoc tier: :public
  require Logger

  alias Lagrange.Metering
  alias Lagrange.Hosting
  alias Lagrange.Hosting.AiToken
  alias Lagrange.Hosting.ApplicationSetting
  alias Lagrange.ModelAccess.Api.Provider.Anthropic
  alias Lagrange.ModelAccess.Backend

  @models ~w(claude-haiku-4-5 claude-sonnet-5-6 claude-sonnet-5-5)
  @default_model "claude-haiku-4-5"
  @embedding_model "text-embedding-3-small"
  @embedding_dimensions 1536
  @cap_setting "AI_MONTHLY_TOKENS"
  @default_cap 2_000_000
  @max_tokens 1024
  @max_inputs 2048
  @max_input_bytes 1_000_000
  @openai "https://api.openai.com/v1/embeddings"
  @request_fields ~w(system messages tools tool_choice max_tokens temperature)

  @type admission :: %{
          project_ref: String.t(),
          tenant_ref: String.t(),
          remaining: pos_integer()
        }

  @type reply :: %{
          text: String.t(),
          usage: %{input_tokens: non_neg_integer(), output_tokens: non_neg_integer()},
          tool_calls: [%{id: String.t(), name: String.t(), input: map()}],
          stop_reason: String.t() | nil
        }

  @doc "The models an application may ask for, the default first."
  def models, do: @models

  @doc "The model `embeddings/2` answers with."
  def embedding_model, do: @embedding_model

  @doc "The default monthly cap, in chat tokens."
  def default_cap, do: @default_cap

  @doc "The application setting that holds the monthly cap."
  def cap_setting, do: @cap_setting

  @doc "`project_ref`'s `LAGRANGE_AI_TOKEN`, while it has `chat` installed."
  defdelegate token(project_ref), to: AiToken, as: :issue

  @doc """
  Answers `request` (an Anthropic Messages body) for the application holding
  `token`, or already admitted by `admit/1`, calling
  `on_event.({:text, chunk})` as the reply streams. `max_tokens` is held to
  #{@max_tokens} and to what remains of the month's cap.
  """
  @spec chat(String.t() | nil | admission(), map(), (term() -> term())) ::
          {:ok, reply()}
          | {:error, :unknown_token | {:cap_reached, DateTime.t()} | :not_configured | term()}
  def chat(admitted, request, on_event \\ fn _event -> :ok end)

  def chat(%{remaining: remaining} = app, request, on_event) do
    with {:ok, key} <- key(:anthropic_key) do
      model = model(request["model"], app)

      body =
        request
        |> Map.take(@request_fields)
        |> Map.merge(%{
          "model" => model,
          "max_tokens" => max_tokens(request["max_tokens"], remaining)
        })

      call_id = Ash.UUID.generate()

      result = Anthropic.messages(body, key: key, on_event: on_event, req_options: req_options())
      record(app, "chat", model, call_id, usage_of(result))

      case result do
        {:ok, reply} -> {:ok, Map.take(reply, [:text, :usage, :tool_calls, :stop_reason])}
        {:error, reason, _partial} -> {:error, reason}
      end
    end
  end

  def chat(token, request, on_event) do
    with {:ok, app} <- admit(token), do: chat(app, request, on_event)
  end

  @doc """
  Whether the application holding `token` may call the model now: the
  token stands and the month's use is under the cap. The admission carries
  the tokens that remain.
  """
  @spec admit(String.t() | nil) ::
          {:ok, admission()} | {:error, :unknown_token | {:cap_reached, DateTime.t()}}
  def admit(token) do
    with {:ok, app} <- AiToken.resolve(token),
         {:ok, remaining} <- remaining(app) do
      {:ok, Map.put(app, :remaining, remaining)}
    end
  end

  @doc """
  Embeds `inputs` with `#{@embedding_model}` at #{@embedding_dimensions}
  dimensions, at most #{@max_inputs} inputs and #{@max_input_bytes} bytes a
  request. The tokens are recorded and never counted toward the cap or the
  allowance.
  """
  @spec embeddings(String.t() | nil, [String.t()]) ::
          {:ok, %{embeddings: [[float()]], tokens: non_neg_integer()}}
          | {:error,
             :unknown_token
             | :not_configured
             | {:too_many_inputs, pos_integer()}
             | {:input_too_large, pos_integer()}
             | term()}
  def embeddings(token, inputs) when is_list(inputs) do
    with {:ok, app} <- AiToken.resolve(token),
         :ok <- bounded(inputs),
         {:ok, key} <- key(:openai_key) do
      body = %{
        "model" => @embedding_model,
        "input" => inputs,
        "dimensions" => @embedding_dimensions
      }

      request = [method: :post, url: @openai, json: body, auth: {:bearer, key}] ++ req_options()

      case Lagrange.Http.request(__MODULE__, request,
             cap: @max_inputs * @embedding_dimensions * 32
           ) do
        {:ok, %{body: %{"data" => data} = response}} ->
          tokens = get_in(response, ["usage", "total_tokens"]) || 0

          record_unit(
            app,
            "embeddings",
            @embedding_model,
            Ash.UUID.generate(),
            :embedding_tokens,
            tokens
          )

          {:ok,
           %{
             embeddings: data |> Enum.sort_by(& &1["index"]) |> Enum.map(& &1["embedding"]),
             tokens: tokens
           }}

        {:ok, %{status: status}} ->
          {:error, {:provider_status, status}}

        {:error, %{status: nil, reason: reason}} ->
          {:error, reason}

        {:error, %{status: status}} ->
          {:error, {:provider_status, status}}
      end
    end
  end

  @doc """
  `project_ref`'s chat tokens this calendar month (UTC) and its cap, for the
  card that shows them.
  """
  @spec month_use(String.t(), String.t()) :: %{used: non_neg_integer(), cap: pos_integer()}
  def month_use(tenant_ref, project_ref) do
    {from, to} = month()
    %{used: Metering.project_tokens(tenant_ref, project_ref, from, to), cap: cap(project_ref)}
  end

  defp remaining(app) do
    {from, to} = month()
    used = Metering.project_tokens(app.tenant_ref, app.project_ref, from, to)

    case cap(app.project_ref) - used do
      remaining when remaining > 0 -> {:ok, remaining}
      _spent -> {:error, {:cap_reached, to}}
    end
  end

  defp max_tokens(requested, remaining) when is_integer(requested) and requested > 0,
    do: Enum.min([requested, @max_tokens, remaining])

  defp max_tokens(_requested, remaining), do: min(@max_tokens, remaining)

  defp bounded(inputs) when length(inputs) > @max_inputs,
    do: {:error, {:too_many_inputs, @max_inputs}}

  defp bounded(inputs) do
    if Enum.reduce(inputs, 0, &(byte_size(&1) + &2)) > @max_input_bytes,
      do: {:error, {:input_too_large, @max_input_bytes}},
      else: :ok
  end

  defp month do
    today = Date.utc_today()
    first = Date.beginning_of_month(today)
    next = first |> Date.add(Date.days_in_month(first))
    {DateTime.new!(first, ~T[00:00:00], "Etc/UTC"), DateTime.new!(next, ~T[00:00:00], "Etc/UTC")}
  end

  defp cap(project_ref) do
    with {:ok, [setting]} <-
           Hosting.list_application_settings(project_ref,
             query: [filter: [name: @cap_setting], limit: 1],
             authorize?: false
           ),
         value when is_binary(value) <- ApplicationSetting.effective(setting),
         {cap, ""} when cap >= 0 <- Integer.parse(String.trim(value)) do
      cap
    else
      {:ok, []} ->
        @default_cap

      unreadable ->
        Logger.warning(
          "#{@cap_setting} of project #{project_ref} is unreadable (#{inspect(unreadable)}); " <>
            "the default #{@default_cap} holds"
        )

        @default_cap
    end
  end

  defp model(model, _app) when model in @models, do: model
  defp model(nil, _app), do: @default_model

  defp model(other, app) do
    Logger.warning(
      "project #{app.project_ref} asked for model #{inspect(other)}, not on the menu; " <>
        "#{@default_model} answers"
    )

    @default_model
  end

  defp key(name) do
    case Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])[name] do
      key when is_binary(key) and key != "" -> {:ok, key}
      _unset -> {:error, :not_configured}
    end
  end

  defp req_options,
    do: Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])[:req_options] || []

  defp usage_of({:ok, reply}), do: reply.usage
  defp usage_of({:error, _reason, reply}), do: reply.usage

  defp record(app, call, model, call_id, usage) do
    record_unit(app, call, model, call_id, :input_tokens, usage.input_tokens)
    record_unit(app, call, model, call_id, :output_tokens, usage.output_tokens)
  end

  defp record_unit(_app, _call, _model, _call_id, _unit, quantity) when quantity in [nil, 0],
    do: :ok

  defp record_unit(app, call, model, call_id, unit, quantity) do
    attrs = %{
      source: "application",
      source_event_id: "#{call}:#{call_id}:#{unit}",
      key_origin: :platform_synthesized,
      tenant_ref: app.tenant_ref,
      project_ref: app.project_ref,
      call: call,
      quantity: Decimal.new(quantity),
      unit: unit,
      model_ref: model,
      backend_kind: Backend.recorded_as(:app_gateway),
      funding_source: :platform_supplied,
      measurement: :self_reported,
      measurement_detail: "the model provider's usage figures, read from its response"
    }

    case Metering.record_consumption(attrs, authorize?: false) do
      {:ok, _record} ->
        :ok

      {:error, error} ->
        Logger.error(
          "an application's #{unit} for project #{app.project_ref} was not recorded; " <>
            "recording an accounting gap"
        )

        _ = Metering.Workers.MeteringWriter.gap(attrs, error)
        :ok
    end
  end
end
