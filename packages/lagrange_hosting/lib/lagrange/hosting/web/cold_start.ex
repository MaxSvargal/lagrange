defmodule Lagrange.Hosting.Web.ColdStart do
  @moduledoc """
  Answers a request for a tenant hostname whose sandbox is not running.

  `Lagrange.Hosting.Routing.RouteSource` gives Caddy a route only for a `:running`
  sandbox, so a stopped sandbox's hostname falls through Caddy's catch-all to
  here and the warm path has nothing added. Hosting's `endpoint_plugs/0`
  puts it in the product's endpoint before `Plug.Parsers` (`web-shell/FR-433`):
  tenant hostnames have no prefix for `host:` to match, and only a held
  request it forwards has its body read. An unresolvable hostname passes
  through to the router's not-found, keeping "unknown" distinct from
  "starting".

  Every row reads the mechanism's report, not the registry's belief
  (`Lagrange.Hosting.GatewayBackend` carries both as `reported` and `recorded`).

  | Sandbox | Answer |
  |---|---|
  | hostname resolves to nothing | pass through -- the router's not-found |
  | any state, `/robots.txt`, environment holds a crawler file | `200` with the stored text, nothing started |
  | `:stopped`, `:on_demand` | enqueue one start, `503` + `Retry-After`, refreshing page |
  | `:starting` / `:provisioning` | the same `503`, no second start |
  | not running, `:always_running`, drifted or recorded `:stopped` | enqueue one repair, the same `503` |
  | not running, `:always_running`, otherwise | `503` fault page, nothing started |
  | `:failed`, drifted | enqueue one repair, the same `503` |
  | `:failed`, not drifted | `503` fault page, nothing started, logged at debug |
  | `:running`, the edge's dial failed, nothing built | `503` not-published-yet page, `noindex`, nothing queued |
  | `:running`, the edge's dial failed | `503` + `Retry-After`, one application check queued |
  | `:running` | `503` + `Retry-After` -- the route is missing; a `Lagrange.Hosting.Routing.CaddyReconciler` pass is requested |

  The start runs as `Lagrange.Hosting.Workers.ColdStartWorker`. Where a row
  above says the `503` for a waking sandbox (`:stopped`, `:starting`,
  `:provisioning`, or a repair just enqueued):

  * a cookie-less `GET` or `HEAD` with no `Authorization`, for a path the
    environment's `Lagrange.Hosting.Routing.PageSnapshot` holds, gets the
    snapshot at once: `200`, `Cache-Control: no-store`, `X-Lagrange-Snapshot`
    with the capture time, and, on HTML, a saved-copy banner and a script that
    probes the page with `HEAD` and `X-Lagrange-Snapshot-Probe` until it stops
    getting `503`, then reloads it or sends the form it held (`sandbox/FR-331`);
  * a request whose `Accept` names `text/html` is held up to `hold_ms` while
    the start runs, then gets a `307` to the same URL if the sandbox runs,
    else the `503` (`sandbox/FR-332`);
  * any other request (a webhook, an API call) is held up to
    `webhook_hold_ms` and, once the sandbox has an address, forwarded to it
    with its method, headers and body (up to 8 MB); the sender gets the
    application's own status, headers and body, or the `503` at the bound
    (`sandbox/FR-348`).

  At most 32 are held per environment, in the `Holds` registry; one over the
  bound, and the probe, are answered at once.

  Configured under `config :lagrange_hosting, Lagrange.Hosting.Web.ColdStart`:
  `platform_hosts:`, more hostnames that skip the lookup,
  `retry_after_seconds:`, `hold_ms:` (8000; `0` turns every hold off),
  `webhook_hold_ms:` (25000; `0` holds a webhook `hold_ms` and redirects it
  as a page) and `snapshot_max_bytes:` (5 MB; `0` turns the capture off).
  """
  @moduledoc tier: :public
  @behaviour Plug

  import Plug.Conn

  alias Lagrange.Hosting.GatewayBackend
  alias Lagrange.Hosting.Routing
  alias Lagrange.Hosting.Routing.CaddyClient
  alias Lagrange.Hosting.Routing.CaddyReconciler
  alias Lagrange.Hosting.Routing.HostResolution
  alias Lagrange.Hosting.Routing.PageSnapshot
  alias Lagrange.Hosting.Routing.RouteSource
  alias Lagrange.Hosting.Workers.ColdStartWorker

  require Logger

  # Seconds. Short: the page's refresh interval is what the requester feels.
  @default_retry_after 5

  @default_hold_ms 8_000
  @default_webhook_hold_ms 25_000
  @forward_max_bytes 8_000_000
  @hop_headers ~w(connection keep-alive proxy-connection te trailer transfer-encoding upgrade content-length)
  @hold_bound 32
  @default_snapshot_max_bytes 5_000_000
  @hold_poll_ms 250
  @probe_header "x-lagrange-snapshot-probe"

  @swap_script ~S"""
  (function () {
    var live = false, held = null, tries = 0;
    var banner = document.getElementById("lagrange-snapshot");
    document.addEventListener("submit", function (event) {
      if (live) return;
      event.preventDefault();
      event.stopImmediatePropagation();
      held = { form: event.target, submitter: event.submitter || null };
      if (banner) banner.textContent = "Waking up, your form is sent as soon as the site answers";
    }, true);
    function token(html) {
      var doc = new DOMParser().parseFromString(html, "text/html");
      var meta = doc.querySelector('meta[name="csrf-token"]');
      var input = doc.querySelector('input[name="_csrf_token"]');
      return (meta && meta.content) || (input && input.value) || null;
    }
    function send() {
      live = true;
      var form = held.form, submitter = held.submitter;
      fetch(location.href, { cache: "no-store", credentials: "same-origin" })
        .then(function (response) { return response.text(); })
        .then(function (html) {
          var fresh = token(html);
          if (!fresh) return;
          form.querySelectorAll('input[name="_csrf_token"]').forEach(function (input) { input.value = fresh; });
        })
        .catch(function () {})
        .then(function () { form.requestSubmit(submitter); });
    }
    function probe() {
      tries += 1;
      fetch(location.href, { method: "HEAD", cache: "no-store", credentials: "omit", headers: { "x-lagrange-snapshot-probe": "1" } })
        .then(function (response) { response.status === 503 ? later() : (held ? send() : location.reload()); }, later);
    }
    function later() { if (tries < 300) setTimeout(probe, 1000); }
    later();
  })();
  """

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%Plug.Conn{host: host} = conn, _opts) do
    if platform_host?(host) do
      conn
    else
      dispatch(conn, host)
    end
  end

  # Spares the platform's own traffic a database read per request. Unknown
  # hostnames pass through either way.
  defp platform_host?(host) do
    host in platform_hosts()
  end

  defp platform_hosts do
    configured = Keyword.get(config(), :platform_hosts, [])
    ["localhost", "127.0.0.1" | endpoint_host()] ++ configured
  end

  defp endpoint_host do
    endpoint = Lagrange.Config.get_env(:lagrange_web_kit, :endpoint)
    if endpoint && Process.whereis(endpoint), do: [endpoint.host()], else: []
  end

  defp config, do: Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])

  defp dispatch(conn, host) do
    case HostResolution.resolve(host) do
      {:ok, %{environment_id: environment_id}} -> decide(conn, host, environment_id)
      # Unknown host, inactive tenant, unknown environment: the router answers,
      # so an inactive tenant's hostname does not reveal it is known.
      _not_ours -> conn
    end
  end

  # The crawler file is decided before any start decision, so a crawler asking for `/robots.txt` never boots a stopped on-demand container.
  defp decide(conn, host, environment_id) do
    case crawler_file(conn, environment_id) do
      content when is_binary(content) -> serve_crawler_file(conn, content)
      nil -> decide_start(conn, host, environment_id)
    end
  end

  defp crawler_file(%Plug.Conn{request_path: path}, environment_id) do
    if path == CaddyClient.crawler_path() do
      case Lagrange.Hosting.Routing.crawler_file(environment_id, authorize?: false) do
        {:ok, %{content: content}} -> content
        # A failed read leaves the request to the start decision.
        _none_or_failed -> nil
      end
    end
  end

  # The builder's stored text; nothing is read from the sandbox.
  defp serve_crawler_file(conn, content) do
    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(200, content)
    |> halt()
  end

  defp decide_start(conn, host, environment_id) do
    # The report, not the state table: repair depends on what the mechanism
    # reported against what the row believes, which the state table collapses.
    case GatewayBackend.sandbox_report(environment_id) do
      {:ok, state} -> answer(conn, host, environment_id, state)
      _not_ours -> conn
    end
  end

  # A drifted `:always_running` environment is repaired, and so is one whose
  # row reads `stopped`: it owes a running sandbox, and the idle sweep may have
  # stopped it while it was `:on_demand`, or pressure eviction under load
  # (`sandbox/FR-329`). One reporting `:unknown` is a fault.
  defp answer(conn, host, environment_id, %{availability_mode: :always_running} = report)
       when report.state != :running do
    if drifted?(report) or owed_start?(report) do
      Logger.warning(
        "cold start: an :always_running environment's sandbox is #{report.reported} " <>
          "while its record reads #{report.recorded}. Repairing from the request path."
      )

      wake(conn, environment_id)
    else
      Logger.error(
        "cold start: #{host}'s :always_running sandbox is #{report.reported} and its " <>
          "record reads #{inspect(report.recorded)}. Not started from the request path -- " <>
          "a sandbox the platform itself made unavailable is a fault to report."
      )

      unavailable(conn)
    end
  end

  defp answer(conn, _host, environment_id, %{state: :stopped}), do: wake(conn, environment_id)

  # A stopped sandbox whose compute left with a previous release: the same
  # wake, which the repair climbs from `:absent`.
  defp answer(conn, host, environment_id, %{recorded: :stopped, reported: :absent}) do
    Logger.warning(
      "cold start: #{host}'s stopped sandbox is absent. Rebuilding its compute from the request path."
    )

    wake(conn, environment_id)
  end

  defp answer(conn, _host, environment_id, %{state: state})
       when state in [:starting, :provisioning] do
    waking(conn, environment_id)
  end

  defp answer(conn, host, environment_id, %{state: :running}) do
    case Enum.flat_map(CaddyClient.failed_headers(), &get_req_header(conn, &1)) do
      [] -> route_missing(conn, host)
      [_status | _rest] -> upstream_failed(conn, environment_id)
    end
  end

  # `:failed` collapses two cases; `report.reported` tells them apart. Compute
  # taken away is repairable; a mechanism that could not answer, or an
  # environment that never had a sandbox, is not -- a request must never
  # provision one.
  defp answer(conn, host, environment_id, %{state: :failed} = report) do
    if drifted?(report) do
      Logger.warning(
        "cold start: #{host}'s sandbox is #{report.reported} while its record reads " <>
          "#{report.recorded}. Rebuilding its compute from the request path."
      )

      wake(conn, environment_id)
    else
      # Debug: a known state, logged where it was recorded, and served on
      # every request a crawler makes.
      Logger.debug(
        "cold start: #{host}'s sandbox is in the failed state. Not started from the request path."
      )

      unavailable(conn)
    end
  end

  defp upstream_failed(conn, environment_id) do
    case GatewayBackend.check_application(environment_id) do
      :nothing_built ->
        not_published(conn)

      :ok ->
        starting(conn)

      {:error, reason} ->
        Logger.error(
          "cold start: could not queue an application check for #{environment_id}: #{inspect(reason)}"
        )

        starting(conn)
    end
  end

  # `state` is the mechanism's report, so `:running` with no mark from the
  # edge means a missing route: the reconciler owns it.
  defp route_missing(conn, host) do
    Logger.warning(
      "cold start: #{host} reached the platform while its sandbox is running, " <>
        "which means its route is missing. Answering as starting; the route " <>
        "reconciler restores it."
    )

    CaddyReconciler.request()
    starting(conn)
  end

  # Drift: the registry believes the sandbox is up, or provisioned and never
  # started, and the mechanism says it is stopped or gone. A `:stopped` row is
  # somebody's decision and is not drift.
  defp drifted?(%{reported: reported, recorded: recorded})
       when reported in [:stopped, :provisioned, :absent] and
              recorded in [:running, :starting, :provisioned],
       do: true

  defp drifted?(%{reported: :absent, recorded: :failed, failure_reason: cause}),
    do: cause in ColdStartWorker.host_causes()

  defp drifted?(_report), do: false

  defp owed_start?(%{recorded: :stopped, reported: reported}),
    do: reported in [:stopped, :provisioned, :absent]

  defp owed_start?(_report), do: false

  # Every request in a herd calls this; `ColdStartWorker`'s unique index makes
  # it one job.
  defp wake(conn, environment_id) do
    case ColdStartWorker.request(environment_id, visitor: true) do
      {:ok, _job} ->
        waking(conn, environment_id)

      {:error, reason} ->
        Logger.error(
          "cold start: could not enqueue a start for #{environment_id}: #{inspect(reason)}"
        )

        unavailable(conn)
    end
  end

  defp waking(conn, environment_id) do
    case snapshot(conn, environment_id) do
      %PageSnapshot{} = page -> serve_snapshot(conn, page)
      nil -> held(conn, environment_id)
    end
  end

  @doc false
  @spec hold_bound() :: pos_integer()
  def hold_bound, do: @hold_bound

  @doc false
  @spec snapshot_max_bytes() :: non_neg_integer()
  def snapshot_max_bytes,
    do: Keyword.get(config(), :snapshot_max_bytes, @default_snapshot_max_bytes)

  defp held(conn, environment_id) do
    hold_ms = Keyword.get(config(), :hold_ms, @default_hold_ms)

    if hold_ms > 0 and get_req_header(conn, @probe_header) == [] and
         Process.whereis(__MODULE__.Holds) do
      {:ok, _owner} = Registry.register(__MODULE__.Holds, environment_id, nil)

      try do
        if Registry.count_match(__MODULE__.Holds, environment_id, :_) <= @hold_bound,
          do: hold(conn, environment_id, hold_ms),
          else: starting(conn)
      after
        Registry.unregister(__MODULE__.Holds, environment_id)
      end
    else
      starting(conn)
    end
  end

  defp hold(conn, environment_id, hold_ms) do
    webhook_hold_ms = Keyword.get(config(), :webhook_hold_ms, @default_webhook_hold_ms)

    with true <- webhook_hold_ms > 0 and not page?(conn),
         {:ok, body, conn} <- read_held_body(conn) do
      deadline = System.monotonic_time(:millisecond) + webhook_hold_ms
      forward(conn, body, environment_id, deadline)
    else
      _page ->
        if awake?(environment_id, System.monotonic_time(:millisecond) + hold_ms),
          do: again(conn),
          else: starting(conn)
    end
  end

  defp page?(conn) do
    conn |> get_req_header("accept") |> Enum.any?(&(&1 =~ ~r/text\/html/i))
  end

  defp read_held_body(conn) do
    case read_body(conn, length: @forward_max_bytes) do
      {:ok, body, conn} -> {:ok, body, conn}
      {:more, _partial, conn} -> {:too_large, conn}
      {:error, reason} -> {:error, reason}
    end
  end

  defp awake?(environment_id, deadline) do
    case GatewayBackend.sandbox_report(environment_id) do
      {:ok, %{state: :running}} -> true
      _not_yet -> later(deadline, fn -> awake?(environment_id, deadline) end, fn -> false end)
    end
  end

  defp later(deadline, again, otherwise) do
    remaining = deadline - System.monotonic_time(:millisecond)

    if remaining > 0 do
      Process.sleep(min(@hold_poll_ms, remaining))
      again.()
    else
      otherwise.()
    end
  end

  defp forward(conn, body, environment_id, deadline) do
    with {:ok, address} <- upstream(environment_id),
         {:ok, response} <- send_upstream(conn, body, address, deadline) do
      answer_from(conn, response)
    else
      _not_yet ->
        later(
          deadline,
          fn -> forward(conn, body, environment_id, deadline) end,
          fn -> starting(conn) end
        )
    end
  end

  defp upstream(environment_id) do
    case GatewayBackend.sandbox_report(environment_id) do
      {:ok, %{state: :running, address: address}} -> {:ok, RouteSource.upstream(address)}
      _not_running -> :not_yet
    end
  end

  # Only a refused connection is tried again: nothing reached the application.
  defp send_upstream(conn, body, address, deadline) do
    remaining = max(deadline - System.monotonic_time(:millisecond), 1)

    case Req.request(
           method: conn.method,
           url: "http://#{address}#{target(conn)}",
           headers: Enum.reject(conn.req_headers, fn {name, _} -> name in @hop_headers end),
           body: body,
           receive_timeout: remaining,
           connect_options: [timeout: remaining],
           retry: false,
           redirect: false,
           decode_body: false,
           compressed: false
         ) do
      {:ok, %Req.Response{} = response} ->
        {:ok, response}

      {:error, %Req.TransportError{reason: :econnrefused}} ->
        :not_listening

      {:error, reason} ->
        Logger.warning("cold start: forwarding a held request failed: #{inspect(reason)}")
        {:ok, :failed}
    end
  end

  defp answer_from(conn, :failed), do: starting(conn)

  defp answer_from(conn, %Req.Response{status: status, headers: headers, body: body}) do
    headers
    |> Enum.reject(fn {name, _} -> name in @hop_headers end)
    |> Enum.reduce(%{conn | resp_headers: []}, fn {name, values}, conn ->
      Enum.reduce(values, conn, &prepend_resp_headers(&2, [{name, &1}]))
    end)
    |> send_resp(status, body)
    |> halt()
  end

  defp target(conn) do
    if conn.query_string == "",
      do: conn.request_path,
      else: conn.request_path <> "?" <> conn.query_string
  end

  defp again(conn) do
    conn
    |> put_resp_header("location", target(conn))
    |> put_resp_header("cache-control", "no-store")
    |> send_resp(307, "")
    |> halt()
  end

  defp snapshot(%Plug.Conn{method: method} = conn, environment_id)
       when method in ["GET", "HEAD"] do
    anonymous? =
      Enum.all?(["cookie", "authorization", @probe_header], &(get_req_header(conn, &1) == []))

    with true <- anonymous?,
         {:ok, %PageSnapshot{} = page} <-
           Routing.page_snapshot(environment_id, conn.request_path, authorize?: false) do
      page
    else
      _none -> nil
    end
  end

  defp snapshot(_conn, _environment_id), do: nil

  defp serve_snapshot(conn, %PageSnapshot{} = page) do
    body =
      if page.content_type =~ ~r/html/i, do: marked(page.body), else: page.body

    conn
    |> put_resp_header("content-type", page.content_type)
    |> put_resp_header("cache-control", "no-store")
    |> put_resp_header("x-lagrange-snapshot", DateTime.to_iso8601(page.captured_at))
    |> send_resp(200, body)
    |> halt()
  end

  defp marked(html) do
    case :binary.matches(html, ["</body>", "</BODY>", "</Body>"]) do
      [] ->
        html <> snapshot_mark()

      matches ->
        {at, _length} = List.last(matches)
        binary_part(html, 0, at) <> snapshot_mark() <> binary_part(html, at, byte_size(html) - at)
    end
  end

  defp snapshot_mark do
    """
    <div id="lagrange-snapshot" role="status" style="position:fixed;inset:auto 0 0 0;z-index:2147483647;padding:.5rem 1rem;font:14px/1.4 ui-sans-serif,system-ui,sans-serif;text-align:center;background:#18181b;color:#fafafa">Saved copy, the live site opens in a moment</div>
    <script>#{@swap_script}</script>
    """
  end

  defp starting(conn) do
    conn
    |> put_resp_header("retry-after", Integer.to_string(retry_after()))
    |> respond(503, page("Starting…", starting_body()))
  end

  defp unavailable(conn), do: respond(conn, 503, page("Unavailable", unavailable_body()))

  defp not_published(conn) do
    conn
    |> put_resp_header("x-robots-tag", "noindex")
    |> respond(503, page("Not published yet", not_published_body(), refresh: false))
  end

  defp respond(conn, status, body) do
    conn
    |> put_resp_content_type("text/html")
    |> send_resp(status, body)
    |> halt()
  end

  defp retry_after do
    Keyword.get(config(), :retry_after_seconds, @default_retry_after)
  end

  # A meta refresh, not a script: `app.js` is not served on a tenant hostname.
  defp page(title, body, opts \\ []) do
    refresh =
      if Keyword.get(opts, :refresh, true),
        do: ~s(<meta http-equiv="refresh" content="#{retry_after()}">),
        else: ""

    """
    <!DOCTYPE html>
    <html lang="en">
    <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    #{refresh}
    <title>#{title}</title>
    <style>
    :root { color-scheme: light dark }
    body { margin: 0; min-height: 100vh; display: grid; place-items: center;
           font: 15px/1.6 ui-sans-serif, system-ui, sans-serif;
           background: #fafafa; color: #18181b }
    @media (prefers-color-scheme: dark) { body { background: #0b0b0f; color: #e8e8ee } }
    main { max-width: 26rem; padding: 2rem; text-align: center }
    h1 { font-size: 1.125rem; font-weight: 600; margin: 0 0 .5rem }
    p { margin: 0; opacity: .7 }
    </style>
    </head>
    <body><main>#{body}</main></body>
    </html>
    """
  end

  defp starting_body do
    """
    <h1>Waking up</h1>
    <p>This site was resting while nobody visited. It opens here in a few seconds, with no need to reload.</p>
    """
  end

  defp not_published_body do
    """
    <h1>This site is not published yet</h1>
    <p>Its owner is still building it. Come back once it is published.</p>
    """
  end

  defp unavailable_body do
    """
    <h1>Unavailable</h1>
    <p>This environment is not currently serving. The operator has been notified.</p>
    """
  end
end
