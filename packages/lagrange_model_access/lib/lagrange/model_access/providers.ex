defmodule Lagrange.ModelAccess.Providers do
  @moduledoc """
  The providers a tier can be bound on, and the environment a launch on each
  one carries (`model-access/FR-027`, `FR-028`).

  Bedrock and vertex run on the platform's own credentials
  (`model-access/FR-019`). Anthropic runs on the platform's credential, or on
  the organization's own key when it holds one (`model-access/FR-039`).
  `configured?/1` checks that the platform's own values are present and
  never returns them.

  `jurisdiction/2` says where a binding's calls are processed
  (`model-access/FR-063`): anthropic and openai in `:us`, bedrock and vertex by their
  region through the region map, the OpenAI-compatible adapter by
  `OPENAI_COMPATIBLE_JURISDICTION`. The map lists only regions inside a
  jurisdiction; vertex's `global` endpoint is `:global`, which no residency
  holds unless it names it. A region outside the map is `:unknown`: the
  boot warns naming it, and no residency holds it, so the binding resolves
  only while the deployment declares none. A misspelled adapter
  jurisdiction stops the boot, since the deployment named a place on
  purpose.

  | Provider | Configured when | Launch environment |
  |---|---|---|
  | anthropic | always: the operator credential is checked at launch, where a missing one is `:unauthenticated` | none added |
  | bedrock | `AWS_REGION` and an AWS credential | `CLAUDE_CODE_USE_BEDROCK=1`, the region and the credential |
  | vertex | `ANTHROPIC_VERTEX_PROJECT_ID` and `CLOUD_ML_REGION` | `CLAUDE_CODE_USE_VERTEX=1`, the project, the region and the credentials file |
  | openai | `CODEX_AUTH_FILE`, the host's ChatGPT sign-in for the Codex CLI | none added |
  | openai_compatible | `OPENAI_COMPATIBLE_BASE_URL`, `OPENAI_COMPATIBLE_MODEL` and `OPENAI_COMPATIBLE_JURISDICTION` | none: only the `:api` backend calls it |
  """

  @aws_credentials ~w(AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
                      AWS_PROFILE AWS_BEARER_TOKEN_BEDROCK)

  @type getenv :: (String.t() -> String.t() | nil)

  @jurisdictions [:us, :eu, :ru]

  @us_regions ~w(us-east-1 us-east-2 us-west-1 us-west-2
                 us-central1 us-east1 us-east4 us-east5 us-south1 us-west1 us-west2 us-west3
                 us-west4)
  @eu_regions ~w(eu-central-1 eu-west-1 eu-west-3 eu-north-1 eu-south-1 eu-south-2
                 europe-west1 europe-west3 europe-west4 europe-west8 europe-west9
                 europe-north1 europe-southwest1 europe-central2)

  @regions Map.merge(
             Map.new(@us_regions, &{&1, :us}),
             Map.new(@eu_regions, &{&1, :eu})
           )
           |> Map.put("global", :global)

  @region_variables [bedrock: "AWS_REGION", vertex: "CLOUD_ML_REGION"]
  @adapter_jurisdiction "OPENAI_COMPATIBLE_JURISDICTION"

  @doc """
  Whether the platform holds what `provider` needs. `getenv` reads a variable,
  `Lagrange.ModelAccess.Credentials.get/1` by default.
  """
  @spec configured?(atom(), getenv()) :: boolean()
  def configured?(provider, getenv \\ &Lagrange.ModelAccess.Credentials.get/1)

  def configured?(:anthropic, _getenv), do: true

  def configured?(:bedrock, getenv) do
    present?(getenv, "AWS_REGION") and
      (present?(getenv, "AWS_BEARER_TOKEN_BEDROCK") or present?(getenv, "AWS_PROFILE") or
         (present?(getenv, "AWS_ACCESS_KEY_ID") and present?(getenv, "AWS_SECRET_ACCESS_KEY")))
  end

  def configured?(:vertex, getenv),
    do: present?(getenv, "ANTHROPIC_VERTEX_PROJECT_ID") and present?(getenv, "CLOUD_ML_REGION")

  def configured?(:openai, getenv), do: present?(getenv, "CODEX_AUTH_FILE")

  def configured?(:openai_compatible, getenv),
    do:
      present?(getenv, "OPENAI_COMPATIBLE_BASE_URL") and
        present?(getenv, "OPENAI_COMPATIBLE_MODEL") and present?(getenv, @adapter_jurisdiction)

  def configured?(_unknown, _getenv), do: false

  @doc """
  The environment a launch on `provider` adds to the child's: the switch
  that selects the provider, then the platform's own values it needs. An
  absent value is left out rather than passed empty.
  """
  @spec env(atom(), getenv()) :: [{String.t(), String.t()}]
  def env(provider, getenv \\ &Lagrange.ModelAccess.Credentials.get/1)

  def env(:bedrock, getenv),
    do: [{"CLAUDE_CODE_USE_BEDROCK", "1"} | pairs(getenv, ["AWS_REGION" | @aws_credentials])]

  def env(:vertex, getenv) do
    names = ~w(ANTHROPIC_VERTEX_PROJECT_ID CLOUD_ML_REGION GOOGLE_APPLICATION_CREDENTIALS)
    [{"CLAUDE_CODE_USE_VERTEX", "1"} | pairs(getenv, names)]
  end

  def env(_anthropic_or_unknown, _getenv), do: []

  @doc false
  @spec jurisdiction(atom(), getenv()) :: {:ok, atom()} | {:error, String.t()}
  def jurisdiction(provider, getenv \\ &Lagrange.ModelAccess.Credentials.get/1),
    do: jurisdiction_of(provider, getenv)

  defp jurisdiction_of(provider, _getenv) when provider in [:anthropic, :openai], do: {:ok, :us}

  defp jurisdiction_of(:openai_compatible, getenv) do
    value = getenv.(@adapter_jurisdiction)

    case Enum.find(@jurisdictions, &(Atom.to_string(&1) == value)) do
      nil ->
        {:error,
         "#{@adapter_jurisdiction} #{inspect(value)} is not one of " <>
           Enum.map_join(@jurisdictions, ", ", &Atom.to_string/1)}

      jurisdiction ->
        {:ok, jurisdiction}
    end
  end

  defp jurisdiction_of(provider, getenv) do
    case Keyword.fetch(@region_variables, provider) do
      {:ok, variable} -> region(variable, getenv.(variable))
      :error -> {:error, "provider #{inspect(provider)} has no jurisdiction"}
    end
  end

  # The boot check of `model-access/FR-063`: a misspelled adapter jurisdiction
  # fails it, a region outside the map warns naming it, and the binding then
  # resolves only while the deployment declares no residency.
  @doc false
  @spec check_regions(getenv()) :: :ok | {:warn, String.t()} | {:error, String.t()}
  def check_regions(getenv \\ &Lagrange.ModelAccess.Credentials.get/1) do
    set =
      for {provider, variable} <-
            @region_variables ++ [openai_compatible: @adapter_jurisdiction],
          present?(getenv, variable),
          do: provider

    answers = for p <- set, do: {p, jurisdiction(p, getenv)}

    unknown =
      for {provider, {:ok, :unknown}} <- answers,
          {:ok, variable} <- [Keyword.fetch(@region_variables, provider)],
          do:
            "#{variable} #{getenv.(variable)} has no jurisdiction: #{provider} calls run while " <>
              "no residency is declared and never under one; add the region to the map in " <>
              inspect(__MODULE__)

    case for({_provider, {:error, message}} <- answers, do: message) do
      [] when unknown == [] -> :ok
      [] -> {:warn, Enum.join(unknown, "; ")}
      problems -> {:error, Enum.join(problems ++ unknown, "; ")}
    end
  end

  defp region(variable, nil), do: {:error, "#{variable} is not set"}
  defp region(_variable, value), do: {:ok, Map.get(@regions, value, :unknown)}

  defp pairs(getenv, names) do
    for name <- names, value = getenv.(name), is_binary(value) and value != "", do: {name, value}
  end

  defp present?(getenv, name) do
    case getenv.(name) do
      value when is_binary(value) -> value != ""
      _absent -> false
    end
  end
end
