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
  use GenServer

  alias Lagrange.Observability.Agent.Sampler
  alias Lagrange.Observability.Agent.Summary

  @max_rows 500

  @type config :: %{
          dir: Path.t(),
          events: [Path.t()],
          filesystems: [String.t()],
          cap: pos_integer(),
          interval_ms: pos_integer(),
          send: (String.t(), map(), integer() -> :ok | {:error, term()})
        }

  @doc """
  The agent's config from `opts`: `dir:`, `events:` (a file or a list), `filesystems:`, `cap:`
  (8,640 batches), `interval_ms:` (10 s) and `send:`, or `url:` and `token:`
  for the HTTP sender.
  """
  @spec config(keyword()) :: config()
  def config(opts) do
    %{
      dir: Keyword.fetch!(opts, :dir),
      events: opts |> Keyword.get(:events) |> List.wrap(),
      filesystems: Keyword.get(opts, :filesystems, ["/"]),
      cap: Keyword.get(opts, :cap, 8_640),
      interval_ms: Keyword.get(opts, :interval_ms, 10_000),
      send:
        Keyword.get_lazy(opts, :send, fn ->
          http(Keyword.fetch!(opts, :url), Keyword.fetch!(opts, :token))
        end)
    }
  end

  @doc "Starts the agent's loop with `config/1`'s options."
  def start_link(opts), do: GenServer.start_link(__MODULE__, config(opts))

  @switches [to: :string, filesystem: :keep, interval: :integer, events: :keep, state: :string]

  @doc """
  Runs the agent from command-line `argv` and blocks until it stops: `--to URL`
  (or `LAGRANGE_OBSERVE_URL`), `--filesystem PATH` (repeatable), `--interval SECONDS`,
  `--events FILE` (repeatable) and `--state DIR` (or `LAGRANGE_OBSERVE_STATE`). The token is read
  from `LAGRANGE_OBSERVE_TOKEN` only. Returns `{:error, message}` instead of raising.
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
      interval_ms: Keyword.get(opts, :interval, 10) * 1000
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
    Sampler.start()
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

  @doc "One interval: buffer a sample and the new event rows, then send what is buffered."
  @spec tick(config(), DateTime.t()) :: :ok
  def tick(config, now) do
    enqueue(config, "metrics", Sampler.sample(now, filesystems: config.filesystems))
    forward(config)
    flush(config)
  end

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

  @doc "Buffers the event rows appended to each events file since the last call, in batches of #{@max_rows}."
  @spec forward(config()) :: :ok
  def forward(config) do
    config.events
    |> Enum.with_index()
    |> Enum.each(fn {path, index} -> forward(config, path, index) end)
  end

  defp forward(config, path, index) do
    name = "offset-" <> Base.url_encode64(:crypto.hash(:sha256, path), padding: false)

    case File.open(path, [:read, :binary]) do
      {:ok, file} ->
        offset = offset(config, path, name, index)
        {:ok, _} = :file.position(file, offset)
        data = IO.binread(file, :eof)
        File.close(file)
        forward_rows(config, name, offset, if(is_binary(data), do: data, else: ""))

      {:error, _} ->
        :ok
    end
  end

  defp offset(config, path, name, index) do
    offset =
      if index == 0 and not File.exists?(Path.join(config.dir, name)),
        do: count(config, "offset"),
        else: count(config, name)

    case File.stat(path) do
      {:ok, %{size: size}} when offset > size -> 0
      _ -> offset
    end
  end

  defp forward_rows(config, name, offset, data) do
    {rows, position} = Summary.live(lines(data), DateTime.utc_now())
    send_rows(config, rows)
    if position, do: put_count(config, name, offset + position)
    :ok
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

  @doc "The HTTP sender: posts each batch to `url/<kind>` under `token`."
  @spec http(String.t(), String.t()) :: (String.t(), map(), integer() -> :ok | {:error, term()})
  def http(url, token) do
    {:ok, _} = Application.ensure_all_started(:req)

    fn kind, body, seq ->
      request = [
        method: :post,
        url: "#{String.trim_trailing(url, "/")}/#{kind}",
        headers: [
          {"authorization", "Bearer " <> token},
          {"x-lagrange-sequence", Integer.to_string(seq)}
        ],
        json: body
      ]

      case Lagrange.Http.request(:observe, request) do
        {:ok, _response} -> :ok
        {:error, %{status: status}} when is_integer(status) -> {:error, {:status, status}}
        {:error, %{reason: reason}} -> {:error, reason}
      end
    end
  end
end
