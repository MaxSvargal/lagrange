defmodule Lagrange.ModelAccess.Images.Gemini do
  @moduledoc """
  The platform's binding of `LagrangeMedia.Providers.Gemini` (`model-access/FR-036`):
  the credential is `config :lagrange_model_access, __MODULE__, api_key:`, and
  every call goes through `Lagrange.Http` under the `:image_generation` port.
  """
  @moduledoc tier: :public

  alias LagrangeMedia.Providers.Gemini

  @cap 40_000_000

  @type error :: Gemini.error()

  @doc "The provider this binding configures."
  @spec provider() :: module()
  def provider, do: Gemini

  @doc "The aspect ratios the provider makes."
  @spec aspects() :: [String.t()]
  defdelegate aspects, to: Gemini

  @doc "Whether a credential is configured."
  @spec configured?() :: boolean()
  def configured?, do: api_key() not in [nil, ""]

  @doc "The options every call to the provider takes: the credential and the HTTP client."
  @spec opts() :: keyword()
  def opts do
    [
      api_key: api_key(),
      req_options: Keyword.get(config(), :req_options, []),
      http: &Lagrange.Http.request(:image_generation, &1, cap: @cap)
    ]
  end

  defp api_key, do: Keyword.get(config(), :api_key)
  defp config, do: Lagrange.ModelAccess.Config.of(__MODULE__)
end
