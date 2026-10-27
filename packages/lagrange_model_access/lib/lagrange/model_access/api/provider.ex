defmodule Lagrange.ModelAccess.Api.Provider do
  @moduledoc """
  A vendor's messages API, as the `:api` kind and the application gateway
  call it (`model-access/FR-052`). One module per vendor names its endpoint.
  """
  @moduledoc tier: :internal

  @type tool_call :: %{id: String.t(), name: String.t(), input: map()}

  @typedoc "`input_tokens` counts every input token, the cached ones included."
  @type usage :: %{
          input_tokens: non_neg_integer(),
          output_tokens: non_neg_integer(),
          cache_read_input_tokens: non_neg_integer(),
          cache_creation_input_tokens: non_neg_integer()
        }

  @type reply :: %{
          id: String.t() | nil,
          model: String.t() | nil,
          text: String.t(),
          content: [map()],
          usage: usage(),
          tool_calls: [tool_call()],
          stop_reason: String.t() | nil
        }

  @doc """
  Streams one messages call. `opts` carries `:key` and may carry
  `:on_event` (called with `{:text, chunk}`) and `:req_options`. An error
  carries the partial reply, so what was consumed is still read.
  """
  @callback messages(body :: map(), opts :: keyword()) ::
              {:ok, reply()} | {:error, term(), reply()}

  @doc "The tokens `reply` reports."
  @callback usage(reply()) :: usage()

  @doc "Whether `reason` says the credential was not accepted."
  @callback unauthenticated?(reason :: term()) :: boolean()
end
