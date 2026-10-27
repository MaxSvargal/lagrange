defmodule Lagrange.Engine.Profiles.Profile do
  @moduledoc """
  What a stage or an item launches with (`agents/FR-275`).

  The launch fields:

    * `tier`, `fallback_tier` -- `:fast`, `:balanced` or `:reasoning`
      (`Lagrange.Engine.Models.tiers/0`), bound to a model by
      `Lagrange.ModelAccess.Tier`; a shipped `fallback_tier` is `:environment`,
      the environment's CLI fallback (`model-access/FR-031`);
    * `ladder` -- one rung per attempt, the last repeating, each
      `%{effort: effort, tier: tier | nil}` (`agents/FR-276`);
    * `max_turns` -- `nil` for no `--max-turns`;
    * `tools` -- the built-in tools as a list, or `:default` (every built-in
      tool), which only a role's shipped default may be;
    * `platform_tools` -- the platform's MCP tools the stage may call.

  Beside them:

    * `escalation` -- the planner's bounds (`agents/FR-289`), string keys;
    * `web_fetch` -- `:first_reader`, `:always` or `:never`
      (`model-access/FR-030`);
    * `prompt` -- the prompt version this subject runs; `nil` is the
      shipped text;
    * `suggestions` -- whether the role's execute reply may carry the
      person's next messages (`agents/FR-293`);
    * `run_budget_usd` -- what one run may spend, in USD, read at the run's
      admission and clamped by its plan's cap (`agents/FR-424`); `nil`
      inherits the shipped default;
    * `image` -- for `image.generate` only: `model`, `max_size`,
      `default_size` and `default_aspect` (`model-access/FR-036`), string
      keys.

  A layer's `settings` is a JSON map naming some of these fields; `cast/1`
  reads it. A field a layer leaves out is inherited. A retired field
  (`switches`, the planner's switch) is dropped and logged, never refused.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Engine.Models

  @fields [
    :tier,
    :fallback_tier,
    :ladder,
    :max_turns,
    :tools,
    :platform_tools,
    :escalation,
    :web_fetch,
    :prompt,
    :suggestions,
    :image,
    :run_budget_usd
  ]

  # Merged key by key rather than replaced: a layer that sets one
  # escalation bound keeps the others.
  @map_fields [:escalation, :image]

  @retired ~w(switches)

  @web_fetch [:first_reader, :always, :never]
  @image_keys ~w(model max_size default_size default_aspect)

  defstruct tier: :balanced,
            fallback_tier: nil,
            ladder: [],
            max_turns: nil,
            tools: [],
            platform_tools: [],
            escalation: %{},
            web_fetch: :first_reader,
            prompt: nil,
            suggestions: false,
            image: %{},
            run_budget_usd: nil

  @type rung :: %{effort: String.t() | nil, tier: atom() | nil}
  @type t :: %__MODULE__{
          tier: atom(),
          fallback_tier: atom() | :environment | nil,
          ladder: [rung()],
          max_turns: pos_integer() | nil,
          tools: :default | [String.t()],
          platform_tools: [String.t()],
          escalation: %{String.t() => term()},
          web_fetch: :first_reader | :always | :never,
          prompt: term(),
          suggestions: boolean(),
          image: %{String.t() => String.t()},
          run_budget_usd: Decimal.t() | nil
        }

  @doc "The fields a layer may set."
  @spec fields() :: [atom()]
  def fields, do: @fields

  @doc "The fields merged key by key."
  @spec map_fields() :: [atom()]
  def map_fields, do: @map_fields

  @doc """
  Reads a layer's settings into typed field values, or the list of problems,
  each `{field, message}`. A field not in `fields/0` is a problem; so is a
  value of the wrong shape. Bounds (ceilings, bound tiers, known tools) are
  `Lagrange.Engine.Profiles.Changes.Validate`'s.
  """
  @spec cast(map()) :: {:ok, %{atom() => term()}} | {:error, [{String.t(), String.t()}]}
  def cast(settings) when is_map(settings) do
    {values, errors} =
      Enum.reduce(settings, {%{}, []}, fn {key, value}, {values, errors} ->
        case field(key) do
          nil ->
            if to_string(key) in @retired do
              Logger.warning("profiles: dropped the retired field #{key}: #{inspect(value)}")
              {values, errors}
            else
              {values, [{to_string(key), "is not a profile field"} | errors]}
            end

          field ->
            case cast_field(field, value) do
              {:ok, cast} -> {Map.put(values, field, cast), errors}
              {:error, message} -> {values, [{Atom.to_string(field), message} | errors]}
            end
        end
      end)

    if errors == [], do: {:ok, values}, else: {:error, Enum.sort(errors)}
  end

  def cast(_settings), do: {:error, [{"settings", "must be a map"}]}

  @doc """
  The settings map of typed values, back to its JSON form: what is stored,
  exported and digested.
  """
  @spec dump(%{atom() => term()}) :: %{String.t() => term()}
  def dump(values) do
    Map.new(values, fn {field, value} -> {Atom.to_string(field), dump_field(field, value)} end)
  end

  defp dump_field(:ladder, rungs) do
    Enum.map(rungs, fn rung ->
      %{"effort" => rung.effort}
      |> then(&if rung[:tier], do: Map.put(&1, "tier", Atom.to_string(rung.tier)), else: &1)
    end)
  end

  defp dump_field(field, value)
       when field in [:tier, :fallback_tier, :web_fetch] and is_atom(value),
       do: value && Atom.to_string(value)

  defp dump_field(:tools, :default), do: "default"
  defp dump_field(:run_budget_usd, %Decimal{} = usd), do: Decimal.to_string(usd, :normal)
  defp dump_field(_field, value), do: value

  defp field(key) when is_atom(key), do: if(key in @fields, do: key)
  defp field(key) when is_binary(key), do: Enum.find(@fields, &(Atom.to_string(&1) == key))
  defp field(_key), do: nil

  defp cast_field(field, value) when field in [:tier, :fallback_tier] do
    cond do
      field == :fallback_tier and is_nil(value) -> {:ok, nil}
      tier = Models.tier(value) -> {:ok, tier}
      true -> {:error, "is not a tier (#{Enum.join(Models.tiers(), ", ")})"}
    end
  end

  defp cast_field(:ladder, rungs) when is_list(rungs) and rungs != [] do
    rungs
    |> Enum.map(&cast_rung/1)
    |> Enum.split_with(&match?({:ok, _}, &1))
    |> case do
      {ok, []} -> {:ok, Enum.map(ok, &elem(&1, 1))}
      {_ok, [{:error, message} | _]} -> {:error, message}
    end
  end

  defp cast_field(:ladder, _other), do: {:error, "must be a non-empty list of rungs"}

  defp cast_field(:max_turns, nil), do: {:ok, nil}
  defp cast_field(:max_turns, n) when is_integer(n) and n > 0, do: {:ok, n}
  defp cast_field(:max_turns, _other), do: {:error, "must be a positive integer"}

  defp cast_field(:tools, tools), do: cast_names(tools)
  defp cast_field(:platform_tools, tools), do: cast_names(tools)

  defp cast_field(:escalation, escalation) when is_map(escalation) do
    escalation = Map.new(escalation, fn {key, value} -> {to_string(key), value} end)

    cond do
      Map.keys(escalation) -- ~w(max_steps max_files on_schema_change) != [] ->
        {:error, "names only max_steps, max_files and on_schema_change"}

      not Enum.all?(Map.take(escalation, ~w(max_steps max_files)), &pos_int?/1) ->
        {:error, "max_steps and max_files must be positive integers"}

      not is_boolean(Map.get(escalation, "on_schema_change", true)) ->
        {:error, "on_schema_change must be true or false"}

      true ->
        {:ok, escalation}
    end
  end

  defp cast_field(:escalation, _other), do: {:error, "must be a map"}

  defp cast_field(:web_fetch, value) do
    case Enum.find(@web_fetch, &(&1 == value or Atom.to_string(&1) == value)) do
      nil -> {:error, "must be first_reader, always or never"}
      mode -> {:ok, mode}
    end
  end

  defp cast_field(:prompt, value), do: {:ok, value}

  defp cast_field(:run_budget_usd, nil), do: {:ok, nil}

  defp cast_field(:run_budget_usd, usd) do
    case usd(usd) do
      %Decimal{} = decimal ->
        if Decimal.compare(decimal, 0) == :lt,
          do: {:error, "must be a number of dollars, 0 or more"},
          else: {:ok, decimal}

      nil ->
        {:error, "must be a number of dollars, 0 or more"}
    end
  end

  defp cast_field(:suggestions, on?) when is_boolean(on?), do: {:ok, on?}
  defp cast_field(:suggestions, _other), do: {:error, "must be true or false"}

  defp cast_field(:image, image) when is_map(image) do
    image = Map.new(image, fn {key, value} -> {to_string(key), value} end)
    sizes = Enum.map(Models.image_sizes(), &Atom.to_string/1)
    aspects = Models.image_aspects()

    cond do
      Map.keys(image) -- @image_keys != [] ->
        {:error, "names only #{Enum.join(@image_keys, ", ")}"}

      not Enum.all?(Map.values(image), &is_binary/1) ->
        {:error, "values must be strings"}

      bad =
          Enum.find(
            ~w(max_size default_size),
            &(Map.has_key?(image, &1) and image[&1] not in sizes)
          ) ->
        {:error, "#{bad} #{image[bad]} is not a size (#{Enum.join(sizes, ", ")})"}

      Map.has_key?(image, "default_aspect") and image["default_aspect"] not in aspects ->
        {:error,
         "default_aspect #{image["default_aspect"]} is not a ratio (#{Enum.join(aspects, ", ")})"}

      true ->
        {:ok, image}
    end
  end

  defp cast_field(:image, _other), do: {:error, "must be a map"}

  defp pos_int?({_key, n}), do: is_integer(n) and n > 0

  defp usd(%Decimal{} = usd), do: usd
  defp usd(usd) when is_integer(usd), do: Decimal.new(usd)
  defp usd(usd) when is_float(usd), do: Decimal.from_float(usd)

  defp usd(usd) when is_binary(usd) do
    case Decimal.parse(usd) do
      {decimal, ""} -> decimal
      _unreadable -> nil
    end
  end

  defp usd(_other), do: nil

  defp cast_rung(%{} = rung) do
    rung = Map.new(rung, fn {key, value} -> {to_string(key), value} end)
    effort = rung["effort"]
    tier = rung["tier"]

    cond do
      Map.keys(rung) -- ["effort", "tier"] != [] ->
        {:error, "a rung names only effort and tier"}

      not (is_nil(effort) or is_integer(Models.effort_rank(effort))) ->
        {:error, "effort #{inspect(effort)} is not one of #{Enum.join(Models.efforts(), ", ")}"}

      not (is_nil(tier) or not is_nil(Models.tier(tier))) ->
        {:error, "tier #{inspect(tier)} is not a tier"}

      true ->
        {:ok, %{effort: effort && to_string(effort), tier: Models.tier(tier)}}
    end
  end

  defp cast_rung(effort) when is_binary(effort), do: cast_rung(%{"effort" => effort})
  defp cast_rung(_other), do: {:error, "each rung must be a map with an effort"}

  defp cast_names(names) when is_list(names) do
    if Enum.all?(names, &is_binary/1),
      do: {:ok, Enum.uniq(names)},
      else: {:error, "must be a list of tool names"}
  end

  defp cast_names(_other), do: {:error, "must be a list of tool names"}

  @doc "Merges cast values onto a profile: map fields key by key, the rest replaced."
  @spec merge(t(), %{atom() => term()}) :: t()
  def merge(%__MODULE__{} = profile, values) do
    Enum.reduce(values, profile, fn
      {field, value}, acc when field in @map_fields ->
        Map.update!(acc, field, &Map.merge(&1 || %{}, value))

      {field, value}, acc ->
        Map.put(acc, field, value)
    end)
  end
end
