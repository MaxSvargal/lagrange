defmodule Axonn.Mailer.CaptureAdapter do
  @moduledoc """
  The test adapter for `Axonn.Mailer`: every message is captured the way
  `Swoosh.Adapters.Test` captures it, and the real transport runs only when a
  test has bound an API-client stub.

  `Swoosh.Adapters.Test` alone is not enough: some tests assert on the mapped
  outcomes (`{:error, {:unreachable, _}}`, `{:refused, 401, _}`) that only
  `Axonn.Mailer.UnisenderGo` produces, while others bind no stub and use
  `assert_email_sent/1`.

  No test ever dials. `config :swoosh, :api_client, false` makes
  `Swoosh.ApiClient.post/4` raise; this module's check is a second lock. The
  check is `api_client` being `false` or `nil`, so a new stub needs no entry
  here. Capture happens in both branches, before the transport.

  It lives under `lib/` because `config/test.exs` is umbrella-wide and
  `apps/axonn_web`'s tests deliver identity mail too; `apps/axonn/test/support`
  is not on that app's load path.
  """

  use Swoosh.Adapter, required_config: []

  alias Swoosh.Email

  @impl Swoosh.Adapter
  def deliver(%Email{} = email, config) do
    capture({:email, email})

    if stubbed?() do
      Axonn.Mailer.UnisenderGo.deliver(email, config)
    else
      {:ok, %{}}
    end
  end

  @impl Swoosh.Adapter
  def deliver_many(emails, config) when is_list(emails) do
    capture({:emails, emails})

    if stubbed?() do
      Enum.reduce_while(emails, {:ok, []}, fn email, {:ok, acc} ->
        case Axonn.Mailer.UnisenderGo.deliver(email, config) do
          {:ok, result} -> {:cont, {:ok, [result | acc]}}
          {:error, reason} -> {:halt, {:error, reason}}
        end
      end)
      |> case do
        {:ok, results} -> {:ok, Enum.reverse(results)}
        error -> error
      end
    else
      {:ok, Enum.map(emails, fn _email -> %{} end)}
    end
  end

  # Copied from `Swoosh.Adapters.Test`, `$callers` included, so mail sent from a
  # task or Oban job still reaches the test process.
  defp capture(message) do
    pids =
      case Axonn.Config.get_env(:swoosh, :shared_test_process) do
        nil -> Enum.uniq([self() | List.wrap(Process.get(:"$callers"))])
        pid -> [pid]
      end

    for pid <- pids, do: send(pid, message)

    :ok
  end

  defp stubbed? do
    case Axonn.Config.get_env(:swoosh, :api_client) do
      false -> false
      nil -> false
      _client -> true
    end
  end
end
