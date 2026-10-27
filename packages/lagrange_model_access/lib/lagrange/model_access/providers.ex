defmodule Lagrange.ModelAccess.Providers do
  @moduledoc """
  The providers a tier can be bound on, and the environment a launch on each
  one carries (`model-access/FR-027`, `FR-028`).

  Bedrock and vertex run on the platform's own credentials
  (`model-access/FR-019`). Anthropic runs on the platform's credential, or on
  the organization's own key when it holds one (`model-access/FR-039`).
  `configured?/1` checks that the platform's own values are present and
  never returns them.

  | Provider | Configured when | Launch environment |
  |---|---|---|
  | anthropic | always: the operator credential is checked at launch, where a missing one is `:unauthenticated` | none added |
  | bedrock | `AWS_REGION` and an AWS credential | `CLAUDE_CODE_USE_BEDROCK=1`, the region and the credential |
  | vertex | `ANTHROPIC_VERTEX_PROJECT_ID` and `CLOUD_ML_REGION` | `CLAUDE_CODE_USE_VERTEX=1`, the project, the region and the credentials file |
  """

  @aws_credentials ~w(AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
                      AWS_PROFILE AWS_BEARER_TOKEN_BEDROCK)

  @type getenv :: (String.t() -> String.t() | nil)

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
