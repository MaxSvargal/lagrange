defmodule LagrangeBrowser.Capture.Browser do
  @moduledoc """
  The capture stage's browser: `capture.mjs` in the platform's sandboxed
  Chromium (`LagrangeBrowser.BrowserSandbox`), with the guarded way out.

  One session serves one capture: `open/1` provisions the sandbox and its
  egress proxy, `capture/3` runs `capture.mjs` for one page into
  `pages/<position>/` of the run directory, and `close/1` destroys both.

  The session's pages share one browser state file in the run directory, so
  the cookie a site's bot check set on one page is sent with the next page
  of that site, as a person's browser would. Cookies stay
  scoped to their own site by the browser.

  ## A page that cannot be captured is the page's failure

  `capture/3` answers `{:failed, reason}` for what `capture.mjs` names (a
  sign-in wall, a CAPTCHA, a load timeout) and for a run that died or ran out
  of time, so the capture goes on with the other pages.
  `{:error, reason}` is kept for what no page can do anything about.

  ## A run that did not finish is lost

  A run that reached the page timeout, hit a sandbox cap or found its
  sandbox gone answers `{:lost, reason}`: the session may still hold its
  browser, or no node at all, so the caller replaces it. The reason is in
  words; the mechanism's term is logged.

  `capture.mjs` is given a deadline `@reserve_ms` short of the page timeout,
  past which it writes the page with what it holds; `cut_short` in the
  snapshot names the steps it stopped, and is logged.
  """
  @moduledoc tier: :extension

  require Logger

  alias LagrangeBrowser.BrowserSandbox

  @owner_ref "platform:template-capture"
  @page_timeout_ms 420_000
  # Closing the browser and writing the snapshot, after the deadline.
  @reserve_ms 30_000
  # The browser's cookies and storage, shared by the session's pages.
  @state "browser-state.json"

  @type session :: BrowserSandbox.session()

  @callback open(keyword()) :: {:ok, term()} | {:error, term()}
  @callback capture(term(), non_neg_integer(), String.t()) ::
              {:ok, String.t()}
              | {:failed, String.t()}
              | {:lost, String.t()}
              | {:error, term()}
  @callback close(term()) :: :ok

  @doc """
  Provisions a capture sandbox with its egress proxy.

  Options: `:egress` (`LagrangeBrowser.EgressProxy`'s options, with
  `:destination`), `:max_body` (the largest response body `capture.mjs`
  keeps, in bytes) and `:page_timeout_ms` (420,000 unless given).
  """
  @spec open(keyword()) :: {:ok, session()} | {:error, term()}
  def open(opts \\ []) do
    dir = BrowserSandbox.workspace("lagrange-capture")
    egress = Keyword.put(Keyword.get(opts, :egress, []), :label, "capture")

    case BrowserSandbox.open(dir, owner_ref: @owner_ref, egress: egress) do
      {:ok, session} ->
        {:ok, Map.merge(session, Map.new(Keyword.take(opts, [:max_body, :page_timeout_ms])))}

      {:error, reason} ->
        File.rm_rf(dir)
        {:error, reason}
    end
  end

  @doc """
  Captures `url` as page `position`. `{:ok, dir}` names the host directory
  `capture.mjs` wrote the snapshot to.
  """
  @spec capture(session(), non_neg_integer(), String.t()) ::
          {:ok, String.t()} | {:failed, String.t()} | {:lost, String.t()} | {:error, term()}
  def capture(session, position, url) do
    relative = "pages/#{position}"
    out = Path.join(session.dir, relative)
    File.rm_rf(out)
    File.mkdir_p!(out)
    File.chmod!(Path.join(session.dir, "pages"), 0o777)
    File.chmod!(out, 0o777)

    args = [
      "/workspace/#{relative}",
      url,
      "--egress",
      BrowserSandbox.egress(session),
      "--state",
      "/workspace/#{@state}",
      "--deadline",
      to_string(page_timeout_ms(session) - @reserve_ms)
      | max_body(session)
    ]

    case BrowserSandbox.exec(
           session,
           BrowserSandbox.node("capture.mjs", args),
           page_timeout_ms(session)
         ) do
      :ok ->
        outcome(out, url)

      {:error, {_command, _status, _stderr} = reason} ->
        {:failed, "the capture browser stopped: #{describe(reason)}"}

      {:error, reason} ->
        Logger.warning("template capture: #{url}'s run was lost: #{inspect(reason)}")
        {:lost, lost(reason, session)}
    end
  end

  defp max_body(%{max_body: bytes}) when is_integer(bytes), do: ["--max-body", to_string(bytes)]
  defp max_body(_session), do: []

  defp lost({:limit_exceeded, :memory}, _session),
    do: "the page needed more memory than the capture browser has"

  defp lost({:could_not_run, {:timeout, _ms}}, session), do: timed_out(session)

  defp lost(reason, session) when reason in [:timeout, {:limit_exceeded, :wall_clock}],
    do: timed_out(session)

  defp lost(_reason, _session), do: "the capture browser stopped before the page was written"

  defp timed_out(session),
    do: "the page did not finish capturing within #{div(page_timeout_ms(session), 1000)} s"

  defp page_timeout_ms(session), do: Map.get(session, :page_timeout_ms) || @page_timeout_ms

  defp outcome(out, url) do
    with {:ok, json} <- File.read(Path.join(out, "snapshot.json")),
         {:ok, snapshot} <- Jason.decode(json) do
      case snapshot do
        %{"failure" => reason} when is_binary(reason) ->
          {:failed, reason}

        %{"cut_short" => [_ | _] = steps} ->
          Logger.warning(
            "template capture: #{url} reached its deadline; cut short: #{Enum.join(steps, ", ")}"
          )

          {:ok, out}

        _captured ->
          {:ok, out}
      end
    else
      _unreadable -> {:failed, "the capture browser wrote no snapshot"}
    end
  end

  defp describe({_command, status, stderr}), do: "exit #{status}: #{String.trim(stderr)}"

  @doc "Destroys the sandbox, its proxy and its directory."
  @spec close(session()) :: :ok
  def close(session), do: BrowserSandbox.close(session, "template capture")
end
