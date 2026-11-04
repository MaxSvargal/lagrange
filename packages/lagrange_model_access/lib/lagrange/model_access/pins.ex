defmodule Lagrange.ModelAccess.Pins do
  @moduledoc """
  The model, effort and fallback model every launch names
  (`model-access/FR-024`, `model-access/FR-027`): platform configuration that
  a backend reads, not a backend's own (`model-access/FR-021`).

      config :lagrange_model_access, Lagrange.ModelAccess.Pins,
        model: "claude-sonnet-5-5",
        effort: "medium",
        fallback_model: nil
  """
  @moduledoc tier: :public

  # A full model id is `claude-` followed by a family and a version, so it
  # carries a digit; every alias the CLI accepts carries none. A cloud
  # provider's id for a catalog model (`Catalog.provider_ids/0`, such as
  # bedrock's `anthropic.claude-...-v1:0`) is pinned too.
  @model_id ~r/\Aclaude-[a-z0-9.-]*[0-9][a-z0-9.-]*\z/

  @type selection :: %{
          model: String.t() | nil,
          effort: String.t() | nil,
          fallback_model: String.t() | nil
        }

  @doc """
  The configured pins, overridden per call by the options of the same names.
  An option that is present wins even when it is `nil`, which is how a caller
  suppresses a default flag rather than replacing it.

  An alias (`opus`, `sonnet`, `default`) raises `ArgumentError`: the CLI's
  meaning for it moves with upgrades. A fallback equal to the model is
  dropped, since the CLI refuses that launch.
  """
  @spec selection(keyword()) :: selection()
  def selection(opts \\ []) do
    pick = fn key -> Keyword.get_lazy(opts, key, fn -> configured(key) end) end

    model = pinned_model!(pick.(:model), :model)
    fallback = pinned_model!(pick.(:fallback_model), :fallback_model)

    %{
      model: model,
      effort: pick.(:effort),
      fallback_model: if(fallback == model, do: nil, else: fallback)
    }
  end

  @doc "One configured pin as written, unvalidated."
  @spec configured(:model | :effort | :fallback_model) :: term()
  def configured(key), do: __MODULE__ |> Lagrange.ModelAccess.Config.of() |> Keyword.get(key)

  defp pinned_model!(nil, _key), do: nil

  defp pinned_model!(model, key) do
    model = to_string(model)

    if Regex.match?(@model_id, model) or model in Lagrange.ModelAccess.Catalog.provider_ids() do
      model
    else
      raise ArgumentError,
            "#{key} #{inspect(model)} is not a pinned model id. An alias resolves to whatever " <>
              "the installed CLI means by it that week; name a full id such as " <>
              "\"claude-sonnet-5\" (`model-access/FR-024`)"
    end
  end
end
