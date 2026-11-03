defmodule LagrangeWeb.Shell.Live.TranscriptPane.Host do
  @moduledoc """
  What the transcript reads from the product that hosts it: the
  conversation's template, its steers and revisions, the words for an
  addressee, a progress answer's words and what follows a run. The host is the `:transcript_host` key
  of `config :lagrange_web_kit, LagrangeWeb.Shell`, read at runtime; without one,
  `LagrangeWeb.Shell.Live.TranscriptPane.Host.Bare` answers.
  """
  @moduledoc tier: :extension

  @typedoc "Where a sentence went, as the host records it."
  @type addressee :: term()

  @callback template(scope :: term(), thread_id :: String.t(), opts :: keyword()) :: term()
  @callback directives(scope :: term(), thread_id :: String.t(), opts :: keyword()) :: [map()]
  @callback revisions(scope :: term(), thread_id :: String.t()) :: [map()]
  @callback design_names(Phoenix.LiveView.Socket.t()) :: %{optional(String.t()) => String.t()}
  @callback addressee_of(message :: map()) :: addressee()
  @callback encode(addressee()) :: String.t()
  @callback label(addressee(), names :: map()) :: String.t()
  @callback answer(facts :: map()) :: [%{text: String.t(), target: String.t() | nil}]
  @callback answered_here(role :: atom() | String.t()) :: String.t()
  @callback send_anyway(role :: atom() | String.t()) :: String.t()
  @callback held_assets(scope :: term(), ids :: [String.t()]) :: [String.t()]
  @callback follow(Phoenix.LiveView.Socket.t(), run_id :: String.t() | nil, delivered :: term()) ::
              Phoenix.LiveView.Socket.t()

  @doc """
  Called on the view's process once the conversation
  `LagrangeWeb.Shell.Live.TranscriptPane.track/2` read off it is drawn, so the
  host can derive again what it reads from `@feed` and the transcript's
  assigns. Not called when an unconnected socket reads in place.
  """
  @callback tracked(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  @optional_callbacks tracked: 1

  @doc "The configured host module."
  @spec configured() :: module()
  def configured do
    :lagrange_web_kit
    |> Lagrange.Config.get_env(LagrangeWeb.Shell, [])
    |> Keyword.get(:transcript_host, LagrangeWeb.Shell.Live.TranscriptPane.Host.Bare)
  end
end
