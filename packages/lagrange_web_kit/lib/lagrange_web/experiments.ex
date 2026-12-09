defmodule LagrangeWeb.Experiments do
  @moduledoc """
  A browser's variant of a declared experiment or flag (`web-shell/FR-1951`,
  `web-shell/FR-1953`, `web-shell/FR-1954`). The variant comes from the
  query parameter `ab_<key>` (`ff_<key>=on|off` for a flag), then the
  deployment's `LAGRANGE_EXPERIMENTS` conclusion, then the browser's stored
  assignment, then its bucket. Assignments live in the signed cookie
  `_lg_xp`; a response that read one is `cache-control: private` and
  `vary: cookie`. An unforced enrolment emits `[:lagrange, :experiment,
  :enrolled]` and a counted goal `[:lagrange, :experiment, :goal]`
  (`observability/FR-047`).

      {conn, variant} = LagrangeWeb.Experiments.variant(conn, :front_door)
      {conn, on?} = LagrangeWeb.Experiments.enabled?(conn, :preview)
      conn = LagrangeWeb.Experiments.goal(conn, :front_door, :brief)
  """
  @moduledoc tier: :public

  import Plug.Conn

  alias LagrangeWeb.Experiments.{Bucket, Config}

  @cookie "_lg_xp"
  @max_age 180 * 86_400
  @enrolled [:lagrange, :experiment, :enrolled]
  @goal [:lagrange, :experiment, :goal]
  @crawler ~r/bot|crawl|spider|slurp|mediapartners|facebookexternalhit|vkshare|yandex|bingpreview|lighthouse|headless/i

  @doc false
  # ⚠️ Read by the `telemetry_declared` gate.
  @spec events() :: [[atom()]]
  def events, do: [@enrolled, @goal]

  @doc "The variant of `key`, enrolling the browser when no other source names one."
  @spec variant(Plug.Conn.t(), atom()) :: {Plug.Conn.t(), atom()}
  def variant(conn, key) do
    declaration = declaration!(key)
    conn = prepare(conn)
    {variant, source, state} = resolve(conn.private.lagrange_experiments, declaration)
    state = put_in(state.read[key], %{variant: variant, forced: forced?(source, state, key)})

    if source == :bucket,
      do: :telemetry.execute(@enrolled, %{count: 1}, %{experiment: key, variant: variant})

    {put_state(conn, state), variant}
  end

  @doc "Whether the flag `key` is on for this browser, enrolling it as `variant/2` does."
  @spec enabled?(Plug.Conn.t(), atom()) :: {Plug.Conn.t(), boolean()}
  def enabled?(conn, key) do
    {conn, variant} = variant(conn, key)
    {conn, variant == :on}
  end

  @doc "The stored or forced variant of `key`, or `nil`; stores nothing."
  @spec peek(Plug.Conn.t(), atom()) :: atom() | nil
  def peek(conn, key) do
    case resolve(state(conn), declaration!(key)) do
      {_variant, :bucket, _state} -> nil
      {variant, _source, _state} -> variant
    end
  end

  @doc "Counts a declared `goal` once per browser whose variant of `key` is stored and unforced."
  @spec goal(Plug.Conn.t(), atom(), atom()) :: Plug.Conn.t()
  def goal(conn, key, goal) do
    declaration = declaration!(key)
    conn = prepare(conn)

    case resolve(conn.private.lagrange_experiments, declaration) do
      {_variant, :stored, %{stored: %{^key => {variant, version, false, goals}}} = state} ->
        if goal in declaration.goals and goal not in goals do
          :telemetry.execute(@goal, %{count: 1}, %{experiment: key, variant: variant, goal: goal})
          put_state(conn, put_in(state.stored[key], {variant, version, false, [goal | goals]}))
        else
          conn
        end

      _other ->
        conn
    end
  end

  @doc """
  What this request read, `%{key => %{variant: atom, forced: boolean}}`; also
  `conn.assigns.lagrange_experiments`.
  """
  @spec assignments(Plug.Conn.t()) :: %{atom() => %{variant: atom(), forced: boolean()}}
  def assignments(conn), do: state(conn).read

  @doc false
  @spec prepare(Plug.Conn.t()) :: Plug.Conn.t()
  def prepare(%Plug.Conn{private: %{lagrange_experiments: _state}} = conn), do: conn

  def prepare(conn) do
    conn = conn |> fetch_query_params() |> fetch_cookies(signed: [@cookie])

    original =
      case conn.cookies[@cookie] do
        %{v: visitor, a: entries} = term when is_binary(visitor) and is_map(entries) -> term
        _absent_or_foreign -> nil
      end

    crawler? =
      conn |> get_req_header("user-agent") |> Enum.any?(&(&1 =~ @crawler))

    state = %{
      visitor: original && original.v,
      stored: (original && original.a) || %{},
      query: conn.query_params,
      crawler?: crawler?,
      read: %{},
      original: original
    }

    conn |> put_state(state) |> register_before_send(&before_send/1)
  end

  defp state(conn), do: prepare(conn).private.lagrange_experiments

  defp put_state(conn, state) do
    conn
    |> put_private(:lagrange_experiments, state)
    |> assign(:lagrange_experiments, state.read)
  end

  defp resolve(%{crawler?: true} = state, declaration),
    do: {declaration.control, :crawler, state}

  defp resolve(state, declaration) do
    %{key: key, version: version} = declaration
    names = Enum.map(declaration.variants, &elem(&1, 0))
    prefix = if declaration.flag, do: "ff_", else: "ab_"

    state =
      case {state.query["#{prefix}#{key}"], state.stored[key]} do
        {"", {_variant, _version, true, _goals}} -> update_in(state.stored, &Map.delete(&1, key))
        _other -> state
      end

    queried = Enum.find(names, &(Atom.to_string(&1) == state.query["#{prefix}#{key}"]))

    cond do
      queried ->
        {queried, :query, store(state, key, {queried, version, true, []})}

      conclusion = Config.conclusion(declaration) ->
        {conclusion, :conclusion, state}

      stored = current(state.stored[key], version, names) ->
        {stored, :stored, state}

      true ->
        state = visitor(state)
        variant = Bucket.variant(key, version, state.visitor, declaration.variants)
        {variant, :bucket, store(state, key, {variant, version, false, []})}
    end
  end

  defp forced?(:stored, state, key), do: elem(state.stored[key], 2)
  defp forced?(:bucket, _state, _key), do: false
  defp forced?(_query_conclusion_or_crawler, _state, _key), do: true

  defp current({variant, version, _forced, _goals}, version, names),
    do: if(variant in names, do: variant)

  defp current(_entry, _version, _names), do: nil

  defp store(state, key, entry), do: state |> visitor() |> put_in([:stored, key], entry)

  defp visitor(%{visitor: nil} = state),
    do: %{state | visitor: Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false)}

  defp visitor(state), do: state

  defp before_send(conn) do
    state = conn.private.lagrange_experiments

    cond do
      state.read != %{} -> conn |> put_cookie(state) |> private_headers()
      state.original && state.stored != state.original.a -> put_cookie(conn, state)
      true -> conn
    end
  end

  defp put_cookie(conn, %{crawler?: true}), do: conn
  defp put_cookie(conn, %{visitor: nil}), do: conn

  defp put_cookie(conn, state) do
    declared = Map.new(Config.declarations(), &{&1.key, &1})

    entries =
      for {key, {variant, version, _forced, _goals} = entry} <- state.stored,
          declaration = declared[key],
          declaration != nil and declaration.version == version and
            Keyword.has_key?(declaration.variants, variant),
          into: %{},
          do: {key, entry}

    term = %{v: state.visitor, a: entries}

    if term == state.original do
      conn
    else
      put_resp_cookie(conn, @cookie, term,
        sign: true,
        http_only: true,
        same_site: "Lax",
        secure: conn.scheme == :https,
        max_age: @max_age
      )
    end
  end

  defp private_headers(conn) do
    cache = conn |> get_resp_header("cache-control") |> Enum.join(", ")
    vary = get_resp_header(conn, "vary")

    conn =
      if cache =~ ~r/private|no-store/i,
        do: conn,
        else: put_resp_header(conn, "cache-control", "private")

    if Enum.any?(vary, &(&1 =~ ~r/(^|,)\s*cookie\s*(,|$)/i)),
      do: conn,
      else: put_resp_header(conn, "vary", Enum.join(vary ++ ["cookie"], ", "))
  end

  defp declaration!(key) do
    Enum.find(Config.declarations(), &(&1.key == key)) ||
      raise ArgumentError, "#{inspect(key)} is not a declared experiment or flag"
  end
end
