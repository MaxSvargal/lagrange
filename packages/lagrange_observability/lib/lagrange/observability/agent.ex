defmodule Lagrange.Observability.Agent do
  @moduledoc """
  The agent one machine runs (`observability/FR-016`): every interval it
  samples the host, forwards the new rows of each gate events file, and sends
  its buffered batches oldest first. Unsent batches are files in its state
  directory, capped by count, the oldest dropped past it and reported as
  `lagrange.agent.dropped_batches`. Each events file's offset is kept on disk,
  so a restart resumes after the last row buffered.
  """
  @moduledoc tier: :internal

  @compile {:no_warn_undefined, :alarm_handler}
  use GenServer

  require Logger

  alias Lagrange.Observability.Agent.Sampler
  alias Lagrange.Observability.Agent.Summary

  @max_rows 500
  @backfill_bytes 4_194_304
  @live_window_s 86_400
  @row_bytes 300

  @type config :: %{
          dir: Path.t(),
          events: [Path.t()],
          filesystems: [String.t()],
          cap: pos_integer(),
          interval_ms: pos_integer(),
          backfill_rate: pos_integer(),
          memory_alarm: float(),
          alarms: (-> [{term(), term()}]),
          send: (String.t(), map(), integer() -> :ok | {:error, term()})
        }

  @doc """
  The agent's config from `opts`: `dir:`, `events:` (a file or a list), `filesystems:`, `cap:`
  (8,640 batches), `interval_ms:` (10 s), `backfill_rate:` (1,000 rows per
  interval), `memory_alarm:` (0.9 of total memory), `alarms:` (the alarm
  handler's list) and `send:`, or `url:` and `token:` for the HTTP sender.
  """
  @spec config(keyword()) :: config()
  def config(opts) do
    %{
      dir: Keyword.fetch!(opts, :dir),
      events: opts |> Keyword.get(:events) |> List.wrap(),
      filesystems: Keyword.get(opts, :filesystems, ["/"]),
      cap: Keyword.get(opts, :cap, 8_640),
      interval_ms: Keyword.get(opts, :interval_ms, 10_000),
      backfill_rate: Keyword.get(opts, :backfill_rate, 1_000),
      memory_alarm: Keyword.get(opts, :memory_alarm, 0.9),
      alarms: Keyword.get(opts, :alarms, &:alarm_handler.get_alarms/0),
      send:
        Keyword.get_lazy(opts, :send, fn ->
          http(Keyword.fetch!(opts, :url), Keyword.fetch!(opts, :token),
            dir: Keyword.fetch!(opts, :dir)
          )
        end)
    }
  end

  @doc "Starts the agent's loop with `config/1`'s options."
  def start_link(opts), do: GenServer.start_link(__MODULE__, config(opts))

  @switches [
    to: :string,
    filesystem: :keep,
    interval: :integer,
    events: :keep,
    state: :string,
    backfill_rate: :integer,
    memory_alarm: :float
  ]

  @doc """
  Runs the agent from command-line `argv` and blocks until it stops: `--to URL`
  (or `LAGRANGE_OBSERVE_URL`), `--filesystem PATH` (repeatable), `--interval SECONDS`,
  `--events FILE` (repeatable), `--backfill-rate ROWS` (per interval),
  `--memory-alarm SHARE` (of total memory) and `--state DIR` (or
  `LAGRANGE_OBSERVE_STATE`). The token is read from `LAGRANGE_OBSERVE_TOKEN`
  only. Returns `{:error, message}` instead of raising.
  """
  @spec main([String.t()]) :: {:error, String.t()}
  def main(argv) do
    case parse(argv) do
      {:ok, opts} -> run(opts)
      {:error, message} = error -> fail(error, message)
    end
  end

  @doc "The agent's options from `argv` and the environment, or `{:error, message}`."
  @spec parse([String.t()]) :: {:ok, keyword()} | {:error, String.t()}
  def parse(argv) do
    case OptionParser.parse(argv, strict: @switches) do
      {opts, _rest, []} -> options(opts)
      {_opts, _rest, [{switch, _} | _]} -> {:error, "unknown or invalid option #{switch}"}
    end
  end

  defp options(opts) do
    url = opts[:to] || Lagrange.Env.get("LAGRANGE_OBSERVE_URL")
    token = Lagrange.Env.get("LAGRANGE_OBSERVE_TOKEN")

    cond do
      url in [nil, ""] -> {:error, "--to URL is required"}
      token in [nil, ""] -> {:error, "LAGRANGE_OBSERVE_TOKEN is not set"}
      true -> {:ok, build(opts, url, token)}
    end
  end

  defp build(opts, url, token) do
    [
      url: url,
      token: token,
      dir: opts[:state] || Lagrange.Env.get("LAGRANGE_OBSERVE_STATE") || state_dir(),
      events: opts |> Keyword.get_values(:events) |> default(List.wrap(events_file())),
      filesystems: opts |> Keyword.get_values(:filesystem) |> default(["/"]),
      interval_ms: Keyword.get(opts, :interval, 10) * 1000,
      backfill_rate: Keyword.get(opts, :backfill_rate, 1_000),
      memory_alarm: Keyword.get(opts, :memory_alarm, 0.9)
    ]
  end

  defp run(opts) do
    {:ok, _} = Application.ensure_all_started(:os_mon)

    case start_link(opts) do
      {:ok, _pid} -> Process.sleep(:infinity)
      {:error, reason} -> fail({:error, inspect(reason)}, inspect(reason))
    end
  end

  defp fail(error, message) do
    IO.puts(:stderr, message)
    error
  end

  defp default([], fallback), do: fallback
  defp default(list, _fallback), do: list

  defp state_dir do
    base = Lagrange.Env.get("XDG_STATE_HOME") || Path.expand("~/.local/state")
    Path.join([base, "lagrange", "observe"])
  end

  defp events_file do
    with git when is_binary(git) <- System.find_executable("git"),
         {dir, 0} <-
           System.cmd(git, ["rev-parse", "--path-format=absolute", "--git-common-dir"],
             stderr_to_stdout: true
           ) do
      Path.join([String.trim(dir), "gatehouse", "events.jsonl"])
    else
      _ -> nil
    end
  end

  @impl GenServer
  def init(config) do
    Sampler.start(config.memory_alarm)
    File.rm(Path.join(config.dir, "plain"))
    File.mkdir_p!(buffer(config))
    send(self(), :tick)
    {:ok, config}
  end

  @impl GenServer
  def handle_info(:tick, config) do
    Process.send_after(self(), :tick, config.interval_ms)
    tick(config, DateTime.utc_now())
    {:noreply, config}
  end

  @doc """
  One interval: buffer a sample with the memory alarm, logged when it
  changes, each events file's new rows, then its history at the backfill
  rate, and send what is buffered.
  """
  @spec tick(config(), DateTime.t()) :: :ok
  def tick(config, now) do
    alarm = memory_alarm(config)

    enqueue(
      config,
      "metrics",
      Sampler.sample(now,
        filesystems: config.filesystems,
        memory_alarm: alarm,
        extra: [{"lagrange.agent.backfill_rows", "{row}", backfill_rows(config), %{}}]
      )
    )

    forward(config)
    flush(config)
  end

  defp memory_alarm(config) do
    alarm = Sampler.memory_alarm(config.alarms.())

    case {count(config, "alarm"), alarm} do
      {0, 1} -> Logger.warning("memory alarm raised on #{host()}")
      {1, 0} -> Logger.warning("memory alarm cleared on #{host()}")
      _same -> :ok
    end

    put_count(config, "alarm", alarm)
    alarm
  end

  defp host, do: :net_adm.localhost()

  @doc "Buffers `body` for the `kind` route under the next sequence number."
  @spec enqueue(config(), String.t(), map()) :: :ok
  def enqueue(config, kind, body) do
    File.mkdir_p!(buffer(config))
    seq = next_seq(config)
    write(config, "batch", JSON.encode!(body), Path.join(buffer(config), "#{seq}.#{kind}.json"))

    case Enum.drop(Enum.reverse(buffered(config)), config.cap) do
      [] ->
        :ok

      over ->
        Enum.each(over, &File.rm!(&1.path))
        put_count(config, "dropped", count(config, "dropped") + length(over))
    end
  end

  @doc """
  Buffers the event rows appended to each events file since the last call,
  in batches of #{@max_rows}, then up to `backfill_rate` of its older rows,
  oldest first, while the buffer holds under half its cap
  (`observability/FR-028`). A file met for the first time starts at its
  rows of the 24 hours before its last row; the rows before that, and
  before a position an earlier agent left without a backfill, are its
  backfill.
  """
  @spec forward(config()) :: :ok
  def forward(config) do
    backfills =
      for {path, index} <- Enum.with_index(config.events),
          {:ok, %{size: size}} <- [File.stat(path)] do
        hash = hash(path)
        {offset, backfill} = position(config, path, hash, index, size)
        forward_live(config, path, "offset-" <> hash, offset)
        {path, hash, backfill}
      end

    Enum.each(backfills, fn {path, hash, backfill} -> backfill(config, path, hash, backfill) end)
  end

  defp hash(path), do: Base.url_encode64(:crypto.hash(:sha256, path), padding: false)

  defp position(config, path, hash, index, size) do
    name = "offset-" <> hash

    case {stored_offset(config, name, index), read_backfill(config, hash)} do
      {nil, _backfill} ->
        start(config, path, hash)

      {offset, _backfill} when offset > size ->
        put_count(config, name, 0)
        {0, put_backfill(config, hash, {0, 0, 0})}

      {offset, nil} ->
        {offset, put_backfill(config, hash, {0, offset, 0})}

      {offset, backfill} ->
        {offset, backfill}
    end
  end

  defp stored_offset(config, name, index) do
    cond do
      File.exists?(Path.join(config.dir, name)) -> count(config, name)
      index == 0 and File.exists?(Path.join(config.dir, "offset")) -> count(config, "offset")
      true -> nil
    end
  end

  defp start(config, path, hash) do
    lines = path |> File.read!() |> lines()
    times = Enum.map(lines, fn {row, _end} -> row_time(row) end)

    {offset, before} =
      case times |> Enum.reject(&is_nil/1) |> List.last() do
        nil ->
          {0, 0}

        last ->
          cutoff = DateTime.add(last, -@live_window_s, :second)

          index =
            Enum.find_index(times, &(&1 != nil and DateTime.compare(&1, cutoff) != :lt)) || 0

          {if(index == 0, do: 0, else: lines |> Enum.at(index - 1) |> elem(1)), index}
      end

    put_count(config, "offset-" <> hash, offset)
    per_row = if before > 0, do: div(offset, before), else: 0
    {offset, put_backfill(config, hash, {0, offset, per_row})}
  end

  defp row_time(%{"at" => at}) when is_binary(at) do
    case DateTime.from_iso8601(at) do
      {:ok, time, _offset} -> time
      _ -> nil
    end
  end

  defp row_time(_row), do: nil

  defp forward_live(config, path, name, offset) do
    data = read_range(path, offset, :eof)
    {rows, position} = Summary.live(lines(data), DateTime.utc_now())
    send_rows(config, rows)
    if position, do: put_count(config, name, offset + position)
    :ok
  end

  defp backfill(config, path, hash, {next, stop, _per_row}) when next < stop do
    if length(buffered(config)) * 2 < config.cap do
      data = read_range(path, next, min(stop - next, @backfill_bytes))

      data =
        if :binary.match(data, "\n") == :nomatch,
          do: read_range(path, next, stop - next),
          else: data

      {head, rest} = Enum.split(lines(data), config.backfill_rate)
      {rows, position} = Summary.chunk(head, held(head, rest))

      if position do
        send_rows(config, rows)
        taken = Enum.count(head, fn {_row, end_at} -> end_at <= position end)
        put_backfill(config, hash, {next + position, stop, div(position, max(taken, 1))})
      end
    end

    :ok
  end

  defp backfill(_config, _path, _hash, _done), do: :ok

  defp held(head, [{row, _end} | _rest]) when head != [] do
    {last, _end_at} = List.last(head)
    key = Summary.key(row)
    if key != nil and key == Summary.key(last), do: MapSet.new([key]), else: MapSet.new()
  end

  defp held(_head, _rest), do: MapSet.new()

  defp read_range(path, from, size) do
    case File.open(path, [:read, :binary]) do
      {:ok, file} ->
        {:ok, _} = :file.position(file, from)
        data = IO.binread(file, size)
        File.close(file)
        if is_binary(data), do: data, else: ""

      {:error, _} ->
        ""
    end
  end

  defp read_backfill(config, hash) do
    with {:ok, text} <- File.read(Path.join(config.dir, "backfill-" <> hash)),
         [next, stop, per_row] <- String.split(text),
         {next, ""} <- Integer.parse(next),
         {stop, ""} <- Integer.parse(stop),
         {per_row, ""} <- Integer.parse(per_row) do
      {next, stop, per_row}
    else
      _ -> nil
    end
  end

  defp put_backfill(config, hash, {next, stop, per_row} = backfill) do
    name = "backfill-" <> hash
    write(config, name, "#{next} #{stop} #{per_row}", Path.join(config.dir, name))
    backfill
  end

  defp backfill_rows(config) do
    config.events
    |> Enum.map(fn path ->
      case read_backfill(config, hash(path)) do
        {next, stop, per_row} when next < stop ->
          div(stop - next, if(per_row > 0, do: per_row, else: @row_bytes))

        _ ->
          0
      end
    end)
    |> Enum.sum()
  end

  defp send_rows(config, rows) do
    rows
    |> Enum.reject(&(&1 == %{}))
    |> Enum.chunk_every(@max_rows)
    |> Enum.each(&enqueue(config, "logs", logs(&1)))
  end

  # Each complete line of `data` decoded, with the byte position just past
  # it; a line that is no JSON object is an empty row, skipped when sent.
  defp lines(data) do
    data
    |> :binary.matches("\n")
    |> Enum.map_reduce(0, fn {position, 1}, start ->
      line = binary_part(data, start, position - start)
      {{row(line), position + 1}, position + 1}
    end)
    |> elem(0)
  end

  defp row(line) do
    case JSON.decode(line) do
      {:ok, %{} = row} -> row
      _ -> %{}
    end
  end

  defp logs(rows) do
    %{
      "resourceLogs" => [
        %{
          "resource" => %{"attributes" => []},
          "scopeLogs" => [
            %{
              "scope" => %{"name" => "lagrange.observe.agent"},
              "logRecords" => Enum.map(rows, &record/1)
            }
          ]
        }
      ]
    }
  end

  defp record(%{"kind" => "state", "subject" => subject} = row) when is_binary(subject),
    do: %{
      "timeUnixNano" => time(row),
      "attributes" => [
        %{"key" => "lagrange.kind", "value" => any("state")},
        %{"key" => "lagrange.subject", "value" => any(subject)},
        %{"key" => "repo", "value" => any(row["repo"])}
      ],
      "body" => any(row["data"])
    }

  defp record(row), do: %{"timeUnixNano" => time(row), "body" => any(row)}

  defp time(%{"at" => at}) when is_binary(at) do
    case DateTime.from_iso8601(at) do
      {:ok, at, _} -> at |> DateTime.to_unix(:nanosecond) |> Integer.to_string()
      _ -> nil
    end
  end

  defp time(_row), do: nil

  defp any(map) when is_map(map),
    do: %{
      "kvlistValue" => %{
        "values" => for({key, value} <- map, do: %{"key" => key, "value" => any(value)})
      }
    }

  defp any(list) when is_list(list), do: %{"arrayValue" => %{"values" => Enum.map(list, &any/1)}}
  defp any(text) when is_binary(text), do: %{"stringValue" => text}
  defp any(int) when is_integer(int), do: %{"intValue" => Integer.to_string(int)}
  defp any(float) when is_float(float), do: %{"doubleValue" => float}
  defp any(bool) when is_boolean(bool), do: %{"boolValue" => bool}
  defp any(nil), do: %{}

  @doc """
  Sends the buffered batches oldest first, stopping at the first failure; once
  all are sent, reports the batches dropped since the last report.
  """
  @spec flush(config()) :: :ok
  def flush(config) do
    sent =
      Enum.reduce_while(buffered(config), :ok, fn batch, :ok ->
        case send_batch(config, batch) do
          :ok ->
            File.rm!(batch.path)
            {:cont, :ok}

          {:error, {:status, status}} when status in [400, 413, 415, 422] ->
            drop(config, batch)

          {:error, :unreadable} ->
            drop(config, batch)

          {:error, _} = error ->
            {:halt, error}
        end
      end)

    dropped = count(config, "dropped")

    if sent == :ok and dropped > 0 do
      body =
        Sampler.sample(DateTime.utc_now(),
          filesystems: [],
          extra: [{"lagrange.agent.dropped_batches", "{batch}", dropped, %{}}]
        )

      if config.send.("metrics", body, next_seq(config)) == :ok,
        do: put_count(config, "dropped", 0)
    end

    :ok
  end

  defp send_batch(config, batch) do
    with {:ok, text} <- File.read(batch.path),
         {:ok, %{} = body} <- JSON.decode(text) do
      config.send.(batch.kind, body, batch.seq)
    else
      _ -> {:error, :unreadable}
    end
  end

  defp drop(config, batch) do
    File.rm(batch.path)
    put_count(config, "dropped", count(config, "dropped") + 1)
    {:cont, :ok}
  end

  @doc "The buffered batches, oldest first."
  @spec buffered(config()) :: [%{seq: integer(), kind: String.t(), path: Path.t()}]
  def buffered(config) do
    dir = buffer(config)

    for name <- File.ls!(dir),
        [seq, kind, "json"] <- [String.split(name, ".")],
        {seq, ""} <- [Integer.parse(seq)] do
      %{seq: seq, kind: kind, path: Path.join(dir, name)}
    end
    |> Enum.sort_by(& &1.seq)
  rescue
    File.Error -> []
  end

  defp next_seq(config) do
    seq = max(System.os_time(:microsecond), count(config, "seq") + 1)
    put_count(config, "seq", seq)
    seq
  end

  defp buffer(config), do: Path.join(config.dir, "buffer")

  defp count(config, name) do
    case File.read(Path.join(config.dir, name)) do
      {:ok, text} ->
        case Integer.parse(String.trim(text)) do
          {value, ""} -> value
          _ -> 0
        end

      {:error, _} ->
        0
    end
  end

  defp put_count(config, name, value) do
    write(config, name, Integer.to_string(value), Path.join(config.dir, name))
  end

  defp write(config, name, data, path) do
    File.mkdir_p!(config.dir)
    tmp = Path.join(config.dir, ".#{name}.#{System.unique_integer([:positive])}.tmp")
    File.write!(tmp, data)
    File.rename!(tmp, path)
  end

  @doc """
  The HTTP sender: posts each batch gzip-compressed to `url/<kind>` under
  `token`; on a 415 it resends the batch plain, and with `dir:` keeps
  sending plain until the agent restarts (`observability/FR-030`). `req:`
  adds Req options.
  """
  @spec http(String.t(), String.t(), keyword()) ::
          (String.t(), map(), integer() -> :ok | {:error, term()})
  def http(url, token, opts \\ []) do
    {:ok, _} = Application.ensure_all_started(:req)
    plain = opts[:dir] && Path.join(opts[:dir], "plain")

    fn kind, body, seq ->
      request =
        [
          method: :post,
          url: "#{String.trim_trailing(url, "/")}/#{kind}",
          headers: [
            {"authorization", "Bearer " <> token},
            {"x-lagrange-sequence", Integer.to_string(seq)}
          ],
          json: body
        ] ++ Keyword.get(opts, :req, [])

      compress? = not (is_binary(plain) and File.exists?(plain))

      case post(request, compress?) do
        {:error, {:status, 415}} when compress? ->
          if plain, do: File.write(plain, "")
          post(request, false)

        result ->
          result
      end
    end
  end

  defp post(request, compress?) do
    case Lagrange.Http.request(:observe, Keyword.put(request, :compress_body, compress?)) do
      {:ok, _response} -> :ok
      {:error, %{status: status}} when is_integer(status) -> {:error, {:status, status}}
      {:error, %{reason: reason}} -> {:error, reason}
    end
  end
end
