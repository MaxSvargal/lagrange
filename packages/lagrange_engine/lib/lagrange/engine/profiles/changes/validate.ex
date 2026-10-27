defmodule Lagrange.Engine.Profiles.Changes.Validate do
  @moduledoc """
  Refuses a configuration row that would launch something the platform
  cannot run (`agents/FR-275/S4`, `model-access/FR-028`), before any
  version is written. An `Lagrange.Engine.Profiles.Layer` needs a subject on
  `Profiles.Subjects`' list; a scope key where the scope needs one; field
  names and shapes from `%Profile{}`; tiers that are bound; ladder efforts
  the tier's model accepts; turns within the subject's ceiling; built-in
  tools from the catalog's list; platform tools from `Engine.Grants`'
  ceilings. A prompt subject carries only `prompt`; `image.generate` carries
  only `image`, naming an enabled image model, and no other subject carries
  `image`. Any other row, a tier binding or a plan cap, is the models
  port's to judge (`Lagrange.Engine.Models.problems/1`, `engine/FR-441`).

  A retired layer carries no settings, so only its key is checked.
  """
  use Ash.Resource.Change

  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Defaults
  alias Lagrange.Engine.Profiles.Loader
  alias Lagrange.Engine.Profiles.Profile
  alias Lagrange.Engine.Profiles.Subjects
  alias Lagrange.Engine.Profiles.ToolCatalog
  alias Lagrange.Engine.Grants
  alias Lagrange.Engine.Models

  @impl true
  def change(changeset, _opts, _context) do
    changeset
    |> problems()
    |> Enum.reduce(changeset, fn {field, message}, acc ->
      Ash.Changeset.add_error(acc, field: field, message: message)
    end)
  end

  @doc "The problems with a changeset's row, each `{field, message}`."
  @spec problems(Ash.Changeset.t()) :: [{atom(), String.t()}]
  def problems(%{resource: Lagrange.Engine.Profiles.Layer} = changeset) do
    get = &Ash.Changeset.get_attribute(changeset, &1)
    subject = get.(:subject)

    key = key_problems(subject, get.(:scope_kind), get.(:scope_key))

    cond do
      key != [] -> key
      get.(:retired) == true -> []
      true -> settings_problems(subject, get.(:settings) || %{}, Loader.tiers())
    end
  end

  def problems(changeset), do: Models.problems(changeset)

  @doc """
  The problems with a layer's settings for `subject`, given the tier
  bindings in force. Pure: the admin's form and `mix lagrange.config.import`
  call it before publishing.
  """
  @spec settings_problems(String.t(), map(), map()) :: [{atom(), String.t()}]
  def settings_problems(subject, settings, tiers) do
    case Profile.cast(settings) do
      {:error, errors} ->
        Enum.map(errors, fn {field, message} -> {:settings, "#{field} #{message}"} end)

      {:ok, values} ->
        Enum.flat_map(values, &field_problems(&1, subject, values, tiers))
        |> Enum.concat(prompt_only(subject, values))
        |> Enum.concat(image_only(subject, values))
        |> Enum.concat(prompt_placement(subject, values))
        |> Enum.map(&{:settings, &1})
    end
  end

  defp key_problems(subject, scope_kind, scope_key) do
    [
      if(not Subjects.valid?(subject), do: {:subject, "#{inspect(subject)} is not a subject"}),
      if(is_nil(Profiles.scope(scope_kind)), do: {:scope_kind, "is not a scope"}),
      if(scope_kind == :global and not is_nil(scope_key),
        do: {:scope_key, "the global layer has no scope key"}
      ),
      if(scope_kind not in [nil, :global] and blank?(scope_key),
        do: {:scope_key, "a #{scope_kind} layer names its #{scope_kind}"}
      )
    ]
    |> Enum.reject(&is_nil/1)
  end

  defp blank?(nil), do: true
  defp blank?(key), do: String.trim(to_string(key)) == ""

  defp field_problems({field, tier}, _subject, _values, tiers)
       when field in [:tier, :fallback_tier] and not is_nil(tier) do
    if Map.get(tiers, tier),
      do: [],
      else: ["#{field} #{tier} is bound to no model in this environment"]
  end

  defp field_problems({:ladder, rungs}, _subject, values, tiers) do
    Enum.flat_map(Enum.with_index(rungs, 1), fn {rung, n} ->
      tier = rung.tier || values[:tier]
      binding = tier && Map.get(tiers, tier)

      cond do
        tier && is_nil(binding) ->
          ["ladder rung #{n}: tier #{tier} is bound to no model in this environment"]

        binding && rung.effort && not Models.accepts_effort?(binding.model, rung.effort) ->
          ["ladder rung #{n}: #{binding.model} (#{tier}) does not accept effort #{rung.effort}"]

        true ->
          []
      end
    end)
  end

  defp field_problems({:max_turns, turns}, subject, _values, _tiers) when is_integer(turns) do
    ceiling = Defaults.ceiling(subject)

    if turns > ceiling,
      do: ["max_turns #{turns} is above the ceiling of #{ceiling} turns for #{subject}"],
      else: []
  end

  defp field_problems({:tools, tools}, _subject, _values, _tiers) when is_list(tools) do
    case tools -- Models.builtin_tools() do
      [] -> []
      unknown -> ["tools #{Enum.join(unknown, ", ")} are not built-in tools"]
    end
  end

  defp field_problems({:platform_tools, tools}, subject, _values, _tiers) do
    case tools -- platform_tools() do
      [] ->
        case tools -- ToolCatalog.grantable_platform_tools(subject) do
          [] ->
            []

          beyond ->
            [
              "platform_tools #{Enum.join(beyond, ", ")}: the #{subject} stage's grant " <>
                "does not hold them"
            ]
        end

      unknown ->
        ["platform_tools #{Enum.join(unknown, ", ")} are not platform tools"]
    end
  end

  defp field_problems({:image, %{"model" => model}}, _subject, _values, _tiers) do
    case Models.current_image_models(
           authorize?: false,
           query: [filter: [model: model, enabled: true], limit: 1]
         ) do
      {:ok, [_model]} -> []
      _none -> ["image model #{model} is not an enabled image model"]
    end
  end

  defp field_problems(_field, _subject, _values, _tiers), do: []

  defp prompt_only(subject, values) do
    if Subjects.kind(subject) == :prompt and Map.keys(values) -- [:prompt] != [],
      do: ["a prompt subject sets only prompt"],
      else: []
  end

  defp image_only(subject, values) do
    cond do
      Subjects.kind(subject) == :image and Map.keys(values) -- [:image] != [] ->
        ["an image subject sets only image"]

      Subjects.kind(subject) != :image and Map.has_key?(values, :image) ->
        ["image is set only on image.generate"]

      true ->
        []
    end
  end

  defp prompt_placement(subject, %{prompt: version}) when not is_nil(version) do
    case Lagrange.Engine.Prompt.Subject.declaration(subject) do
      {:ok, _declaration} -> []
      {:error, reason} -> [reason]
    end
  end

  defp prompt_placement(_subject, _values), do: []

  @doc "Every platform tool a grant can hold."
  @spec platform_tools() :: [String.t()]
  def platform_tools do
    [:variant, :run]
    |> Enum.flat_map(&Map.keys(Grants.ceilings(&1)))
    |> Enum.uniq()
    |> Enum.sort()
  end

  @doc "Why the catalog refuses a binding, in words."
  @spec refusal(atom(), term(), term()) :: String.t()
  def refusal(:unknown_model, model, _provider), do: "the catalog holds no model #{model}"

  def refusal(:provider_does_not_carry, model, provider),
    do: "#{provider} does not carry #{model}"

  def refusal(:no_tools, model, _provider), do: "#{model} does not support tool use"

  def refusal(:provider_not_configured, _model, provider),
    do: "#{provider} has no credentials configured on this platform"
end
