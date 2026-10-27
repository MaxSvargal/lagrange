defmodule Lagrange.Accounts.Unisender.Support.Stub do
  @moduledoc """
  A `Swoosh.ApiClient` that answers whatever the test told it to, and can report
  that it was called.

  ## Why a stub and not a live call

  Three of `accounts/FR-009`'s cases cannot be produced on demand against the
  real provider — a 200 carrying `failed_emails`, a 401, a 429 — and the fourth
  is the assertion that **no** call happens, which a live
  client cannot make at all. `Swoosh.ApiClient` is a global this codebase
  already configures (`config/prod.exs:37` binds `Swoosh.ApiClient.Req`), so
  binding a stub here uses a seam that exists rather than inventing one.

  ⚠️ It is global state, so every module using it runs `async: false` and
  restores the previous client on exit.
  """

  @behaviour Swoosh.ApiClient

  @impl true
  def init, do: :ok

  @impl true
  def post(url, _headers, body, _email) do
    # ⚠️ The real client (`Swoosh.ApiClient.Req`) hands the body to the
    # transport as-is, and a map there raises `not an iodata term`. MEASURED
    # 2026-09-16 on production: every identity email was discarded that way
    # while this stub, which accepted a map, kept the suite green.
    IO.iodata_length(body)

    case Process.whereis(__MODULE__)
         |> then(fn _ -> :persistent_term.get({__MODULE__, :listener}, nil) end) do
      nil -> :ok
      pid -> send(pid, {:unisender_request, url, body})
    end

    :persistent_term.get(
      {__MODULE__, :response},
      {:ok, 200, [], ~s({"status":"success","job_id":"stub","emails":[]})}
    )
  end

  @doc "Bind this stub as the api client for the duration of the test."
  def bind(test_context_owner \\ self()) do
    previous = Lagrange.Config.get_env(:swoosh, :api_client)
    Application.put_env(:swoosh, :api_client, __MODULE__)

    ExUnit.Callbacks.on_exit(fn ->
      Application.put_env(:swoosh, :api_client, previous)
      :persistent_term.erase({__MODULE__, :response})
      :persistent_term.erase({__MODULE__, :listener})
    end)

    _ = test_context_owner
    :ok
  end

  @doc "What the next call answers: `{:ok, status, headers, body}`."
  def respond(response), do: :persistent_term.put({__MODULE__, :response}, response)

  @doc "Send `{:unisender_request, url, body}` to `pid` on every call."
  def record_calls(pid), do: :persistent_term.put({__MODULE__, :listener}, pid)
end
