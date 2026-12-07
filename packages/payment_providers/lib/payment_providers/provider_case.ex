defmodule PaymentProviders.ProviderCase do
  @moduledoc """
  The contract suite every provider passes, over recorded answers, so it
  runs offline:

      defmodule MyProviderTest do
        use PaymentProviders.ProviderCase,
          provider: MyProvider,
          fixtures: "test/fixtures/my_provider.exs"
      end

  `fixtures` is a path to an `.exs` file, or the map it evaluates to:

    * `:env` - the `:payment_providers` environment the provider reads;
    * `:req_options` - the environment key whose Req options the recorded
      answers are plugged into, or `nil` for a provider that calls nothing;
    * `:answers` - `{method, path_regex, match, answer}`: a request whose
      method and path match and whose path or body contains `match` (or
      any, for `nil`) gets `answer`, a `{status, body}` or a list of them
      served in turn, the last one repeated;
    * `:order` - the order `start/3` is called with;
    * `:payments` - `{ref, status}`: `payment/1` of `ref` answers `status`;
    * `:forged` - `{body, headers, ip}`, a notification nobody signed that
      claims the payment `:forged_ref` paid, though its recorded answer is
      not;
    * `:refund` - `{ref, money}` a paid payment refunded twice with one key;
    * `:refund_request` - the path regex of the request that moves money,
      when there is one;
    * `:prepare` - optional, a function from the fixtures to the fixtures,
      run after the environment is set (for a provider that keeps payments
      in memory).

  The cases (`cases/0`): `start` answers a hosted checkout address and a
  ref; `payment` maps each recorded status to one of the four; a forged
  `notification` never marks an order paid; `refund` with one key moves
  money once; `declared` - every host called is in `hosts/0` and
  `secrets/0` names environment variables. `check/3` runs one case and
  answers `:ok` or `{:error, message}` naming the provider. The suite sets
  the application environment, so its tests are `async: false`.
  """
  @moduledoc tier: :public

  alias PaymentProviders.Notification

  @cases [:start, :payment, :notification, :refund, :declared]
  @states [:pending, :waiting_for_capture, :succeeded, :canceled]

  defmacro __using__(opts) do
    quote bind_quoted: [opts: opts] do
      use ExUnit.Case, async: false

      @provider_case_provider Keyword.fetch!(opts, :provider)
      @provider_case_fixtures Keyword.fetch!(opts, :fixtures)

      for name <- PaymentProviders.ProviderCase.cases() do
        @provider_case_name name
        test "#{inspect(@provider_case_provider)} passes the #{name} case" do
          assert :ok =
                   PaymentProviders.ProviderCase.check(
                     @provider_case_name,
                     @provider_case_provider,
                     @provider_case_fixtures
                   )
        end
      end
    end
  end

  @doc "The cases of the suite, in the order they run."
  @spec cases() :: [atom()]
  def cases, do: @cases

  @doc "The recorded fixtures the package ships for one of its own providers."
  @spec fixtures(module()) :: String.t()
  def fixtures(provider) do
    name = provider |> Module.split() |> List.last() |> Macro.underscore()
    Path.join([:code.priv_dir(:payment_providers), "provider_case", name <> ".exs"])
  end

  @doc "Runs case `name` against `provider` over `fixtures`."
  @spec check(atom(), module(), String.t() | map()) :: :ok | {:error, String.t()}
  def check(name, provider, fixtures) when name in @cases do
    fixtures = load(fixtures)

    with_env(fixtures, fn recorder ->
      fixtures = if prepare = fixtures[:prepare], do: prepare.(fixtures), else: fixtures

      case run(name, provider, fixtures, recorder) do
        :ok -> :ok
        {:error, message} -> {:error, "#{inspect(provider)} fails the #{name} case: #{message}"}
      end
    end)
  end

  defp load(path) when is_binary(path), do: path |> Code.eval_file() |> elem(0)
  defp load(%{} = fixtures), do: fixtures

  defp run(:start, provider, fixtures, _recorder) do
    case provider.start(fixtures.order, "https://shop.example/back", "start-key") do
      {:ok, %{ref: ref, redirect: redirect}} when is_binary(ref) and ref != "" ->
        if hosted?(redirect), do: :ok, else: {:error, "redirect #{inspect(redirect)}"}

      other ->
        {:error, "start answered #{inspect(other)}"}
    end
  end

  defp run(:payment, provider, fixtures, _recorder) do
    Enum.find_value(fixtures.payments, :ok, fn {ref, expected} ->
      case provider.payment(ref) do
        {:ok, %{status: ^expected}} when expected in @states -> nil
        other -> {:error, "payment #{ref} should be #{expected}, answered #{inspect(other)}"}
      end
    end)
  end

  defp run(:notification, provider, fixtures, _recorder) do
    {body, headers, ip} = fixtures.forged

    case provider.notification(body, headers, ip) do
      {:ok, ref} -> forged_unpaid(provider, ref, fixtures)
      :ignore -> :ok
      {:error, :unverified} -> :ok
      other -> {:error, "notification answered #{inspect(other)}"}
    end
  end

  defp run(:refund, provider, fixtures, recorder) do
    {ref, money} = fixtures.refund
    first = provider.refund(ref, money, "refund-key")
    second = provider.refund(ref, money, "refund-key")
    moving = moving(recorder, fixtures[:refund_request])

    cond do
      not match?({:ok, _}, first) -> {:error, "refund answered #{inspect(first)}"}
      first != second -> {:error, "a second refund answered #{inspect(second)}"}
      length(moving) > 1 and not Enum.all?(moving, &keyed?/1) -> {:error, "money moved twice"}
      true -> :ok
    end
  end

  defp run(:declared, provider, fixtures, recorder) do
    _calls = for name <- [:start, :payment, :refund], do: run(name, provider, fixtures, recorder)
    hosts = provider.hosts()

    undeclared =
      recorder |> calls() |> Enum.map(&"#{&1.host}:443") |> Enum.uniq() |> Kernel.--(hosts)

    cond do
      undeclared != [] ->
        {:error, "called #{Enum.join(undeclared, ", ")} not in hosts/0"}

      not Enum.all?(provider.secrets(), &(is_binary(&1) and &1 =~ ~r/^[A-Z][A-Z0-9_]*$/)) ->
        {:error, "secrets/0 answered #{inspect(provider.secrets())}"}

      true ->
        :ok
    end
  end

  defp forged_unpaid(provider, ref, fixtures) do
    me = self()

    order =
      Map.merge(
        %{state: :pending},
        Map.take(fixtures.order, [:id, :total_cents, :currency])
      )

    orders = %{
      find: fn _provider, _ref -> {:ok, order} end,
      get: fn _id -> {:ok, order} end,
      mark_paid: fn _order, _payment ->
        send(me, :provider_case_paid)
        :ok
      end
    }

    Notification.confirm(provider, ref, orders)

    receive do
      :provider_case_paid -> {:error, "a forged notification of #{ref} marked the order paid"}
    after
      0 -> :ok
    end
  end

  defp hosted?("https://" <> _rest), do: true
  defp hosted?("/" <> _rest), do: true
  defp hosted?(_redirect), do: false

  defp keyed?(call),
    do: call.raw =~ "refund-key" or Enum.any?(call.headers, fn {_k, v} -> v =~ "refund-key" end)

  defp moving(_recorder, nil), do: []
  defp moving(recorder, path), do: recorder |> calls() |> Enum.filter(&(&1.path =~ path))

  defp with_env(fixtures, fun) do
    env = Map.get(fixtures, :env, [])
    {:ok, recorder} = Agent.start_link(fn -> %{calls: [], served: %{}} end)

    plugged =
      case fixtures[:req_options] do
        nil ->
          []

        key ->
          [
            {key,
             [
               plug:
                 {PaymentProviders.ProviderCase.Answers,
                  {recorder, Map.get(fixtures, :answers, [])}}
             ]}
          ]
      end

    keys = Keyword.keys(env ++ plugged) ++ [:providers]
    saved = Enum.map(keys, &{&1, PaymentProviders.Config.get_env(&1, :provider_case_unset)})

    try do
      Enum.each(env ++ plugged, fn {key, value} ->
        Application.put_env(:payment_providers, key, value)
      end)

      fun.(recorder)
    after
      Enum.each(saved, fn
        {key, :provider_case_unset} -> Application.delete_env(:payment_providers, key)
        {key, value} -> Application.put_env(:payment_providers, key, value)
      end)

      Agent.stop(recorder)
    end
  end

  defp calls(recorder), do: Agent.get(recorder, &Enum.reverse(&1.calls))

  defmodule Numbers do
    @moduledoc false
    @behaviour PaymentProviders.OrderNumbers

    @impl true
    def number(key), do: {:ok, :erlang.phash2(key, 1_000_000) + 1, :new}

    @impl true
    def renumber(key), do: {:ok, :erlang.phash2({key, :renumbered}, 1_000_000) + 1}
  end

  defmodule Answers do
    @moduledoc false
    @behaviour Plug

    @impl true
    def init(opts), do: opts

    @impl true
    def call(conn, {recorder, answers}) do
      {:ok, raw, conn} = Plug.Conn.read_body(conn)
      call = %{host: conn.host, path: conn.request_path, raw: raw, headers: conn.req_headers}
      Agent.update(recorder, &%{&1 | calls: [call | &1.calls]})

      case Enum.find_index(answers, &matches?(&1, conn, raw)) do
        nil ->
          conn
          |> Plug.Conn.put_resp_content_type("text/plain")
          |> Plug.Conn.send_resp(
            404,
            "no recorded answer for #{conn.method} #{conn.request_path}"
          )

        index ->
          {_method, _path, _match, answer} = Enum.at(answers, index)
          {status, body} = served(recorder, index, answer)
          respond(conn, status, body)
      end
    end

    defp matches?({method, path, match, _answer}, conn, raw) do
      conn.method == method and conn.request_path =~ path and
        (is_nil(match) or String.contains?(conn.request_path <> raw, match))
    end

    defp served(_recorder, _index, {_status, _body} = answer), do: answer

    defp served(recorder, index, answers) when is_list(answers) do
      n =
        Agent.get_and_update(
          recorder,
          &{Map.get(&1.served, index, 0),
           put_in(&1, [:served, index], Map.get(&1.served, index, 0) + 1)}
        )

      Enum.at(answers, n, List.last(answers))
    end

    defp respond(conn, status, body) when is_binary(body) do
      conn |> Plug.Conn.put_resp_content_type("text/xml") |> Plug.Conn.send_resp(status, body)
    end

    defp respond(conn, status, body) do
      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.send_resp(status, Jason.encode!(body))
    end
  end
end
