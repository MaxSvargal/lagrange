defmodule Lagrange.Loop.Fleet do
  @moduledoc """
  One read of an operator's products across the loop hosts of the fleet file
  (`coding-loop/FR-2055`). `rows/2` asks every loop host, in parallel and
  within 20 s, for `fleet --here --json` of each of its products; a host that
  does not answer gives one row per product naming the host and the error.
  `here/2` builds the row of the checkout at `root`, with the base verdict, the
  newest ledger entry time and the open items a strategist pass wakes on
  (`coding-loop/FR-2057`); a source with no record
  gives `%{"missing" => reason}` in its field, never a failed row.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.OpenSpec.Land.{Main, Store}
  alias Lagrange.Loop.{Config, Digest, ForecastReport, Inbox, Orchestrator, Strategy}
  alias Lagrange.Loop.Steward.Repository
  alias Lagrange.Loop.Store.Event

  @ssh_s 20

  @doc """
  The rows of the products of `operator:` (every product without one) on
  each loop host. `file:` replaces the configured fleet file, `runner:`
  the ssh call, a `(host, product, dir) -> {:ok, json} | {:error, reason}`.
  """
  @spec rows(Path.t(), keyword()) :: {:ok, [map()]} | {:error, String.t()}
  def rows(root, opts \\ []) do
    config = Config.load(root)[:fleet]
    runner = opts[:runner] || (&ssh/3)

    with {:ok, file} <- file(root, opts[:file] || config[:file]),
         {:ok, fleet} <- fleet(file) do
      mine = products(root, opts[:operator])

      jobs =
        for host <- List.wrap(fleet["hosts"]),
            host["role"] in [:loop, "loop"],
            product <- List.wrap(host["products"]),
            mine == :all or product in mine,
            do: {host, product}

      {:ok,
       jobs
       |> Task.async_stream(fn {host, product} -> ask(runner, host, product, config) end,
         timeout: @ssh_s * 1000,
         on_timeout: :kill_task,
         ordered: true
       )
       |> Enum.zip(jobs)
       |> Enum.map(fn
         {{:ok, row}, _job} -> row
         {{:exit, _}, {host, product}} -> down(host, product, "no answer within #{@ssh_s} s")
       end)}
    end
  end

  @doc "The row of the checkout at `root`: digest, forecast, alerts, drift, waste, weekly figures and decisions."
  @spec here(Path.t(), keyword()) :: map()
  def here(root, opts \\ []) do
    %{
      "product" => Repository.name(root),
      "base" => source(fn -> base(root) end),
      "ledger_at" => source(fn -> ledger_at(root) end),
      "items" =>
        source(fn ->
          for i <- Inbox.items(root),
              trigger <- [trigger(i)],
              trigger != nil,
              do: %{
                "trigger" => trigger,
                "key" => i.key,
                "cause" => cause(i),
                "at" => DateTime.to_iso8601(i.inserted_at)
              }
        end),
      "digest" => source(fn -> Digest.read(root, opts[:digest] || []) end),
      "forecast" =>
        source(fn ->
          ForecastReport.read(root) || missing("no forecast in .git/gatehouse/forecast.json")
        end),
      "alerts" =>
        source(fn ->
          for i <- Inbox.items(root),
              i.kind == "alert",
              do: %{"key" => i.key, "reason" => i.reason, "evidence" => i.evidence}
        end),
      "drift" => source(fn -> last(root, "drift") || missing("no drift window recorded") end),
      "waste" =>
        source(fn ->
          case events(Repository.name(root), "waste") do
            [] -> missing("no waste event recorded")
            rows -> Enum.take(rows, -10)
          end
        end),
      "mistakes" => source(fn -> mistakes(root) end),
      "weekly" =>
        source(fn ->
          List.last(Gatehouse.Events.read(root, kind: "metrics_week")) ||
            missing("no metrics_week event recorded")
        end),
      "decisions" =>
        source(fn ->
          for i <- Gatehouse.OpenSpec.PersonQueue.items(root),
              do:
                Map.new(Map.take(i, [:id, :type, :anchor, :reason]), fn {k, v} ->
                  {to_string(k), v}
                end)
        end)
    }
  end

  @doc "Runs `mix lagrange.loop ARGS` in the checkout of `row`'s product on its loop host."
  @spec remote(Path.t(), map(), [String.t()]) :: {:ok, String.t()} | {:error, String.t()}
  def remote(root, row, args) do
    config = Config.load(root)[:fleet]
    dir = Map.get(config[:checkouts] || %{}, row["product"], "/srv/#{row["product"]}")
    quoted = Enum.map_join(args, " ", &("'" <> String.replace(&1, "'", "'\\''") <> "'"))

    with {:ok, file} <- file(root, config[:file]),
         {:ok, fleet} <- fleet(file) do
      case Enum.find(List.wrap(fleet["hosts"]), &(&1["name"] == row["host"])) do
        nil -> {:error, "no host #{row["host"]} in #{file}"}
        host -> call(host, "cd #{dir} && mix lagrange.loop #{quoted}")
      end
    end
  end

  @doc "`fleet`'s line for one row."
  @spec line(map()) :: String.t()
  def line(%{"error" => error} = row), do: "#{row["host"]} #{row["product"]}: #{error}"

  def line(row) do
    alerts = if is_list(row["alerts"]), do: length(row["alerts"]), else: "?"
    decisions = if is_list(row["decisions"]), do: length(row["decisions"]), else: "?"
    missing = for {k, %{"missing" => _}} <- row, do: k

    "#{row["host"]} #{row["product"]}: #{alerts} alerts, #{decisions} decisions" <>
      if(missing == [], do: "", else: "; missing #{Enum.join(Enum.sort(missing), ", ")}")
  end

  defp file(_root, nil),
    do: {:error, "no fleet file: set loop: [fleet: [file: PATH]] in .gatehouse.exs"}

  defp file(root, path), do: {:ok, Path.expand(path, root)}

  defp fleet(file) do
    case Strategy.literal_file(file) do
      {:ok, fleet} -> {:ok, fleet}
      {:error, :enoent} -> {:error, "no fleet file at #{file}"}
      {:error, reason} -> {:error, reason}
    end
  end

  defp products(_root, nil), do: :all

  defp products(root, operator) do
    case Strategy.newest(root)[operator] do
      nil -> :all
      entry -> for p <- List.wrap(entry.data["priority"]), do: hd(String.split(p, "/"))
    end
  end

  defp ask(runner, host, product, config) do
    dir = Map.get(config[:checkouts] || %{}, product, "/srv/#{product}")

    with {:ok, text} <- runner.(host, product, dir),
         {:ok, %{} = row} <- JSON.decode(text) do
      Map.merge(row, %{"host" => host["name"], "product" => product})
    else
      {:error, reason} -> down(host, product, reason)
      _ -> down(host, product, "no row in the answer")
    end
  end

  defp down(host, product, reason),
    do: %{
      "host" => host["name"],
      "product" => product,
      "error" => "#{host["name"]} unreachable: #{reason}"
    }

  defp ssh(host, _product, dir) do
    with {:ok, out} <- call(host, "cd #{dir} && mix lagrange.loop fleet --here --json"),
         do: {:ok, out |> String.split("\n", trim: true) |> List.last() |> to_string()}
  end

  defp call(host, line) do
    args = ["-o", "BatchMode=yes", "-o", "ConnectTimeout=#{@ssh_s}", host["ssh"], line]

    case Lagrange.Loop.Spawn.cmd("ssh", args, stderr_to_stdout: true, deadline: 60_000) do
      {out, 0} -> {:ok, out}
      {out, status} -> {:error, "ssh exit #{status}: #{out |> String.split("\n") |> hd()}"}
    end
  end

  defp source(read) do
    read.()
  rescue
    e -> missing(Exception.message(e))
  end

  defp missing(reason), do: %{"missing" => reason}

  defp base(root) do
    dir = Store.dir(root)

    with %{} = record <- Main.read(dir),
         {:ok, stat} <- File.stat(Main.path(dir), time: :posix) do
      %{
        "state" => record["state"],
        "sha" => record["sha"],
        "at" => stat.mtime |> DateTime.from_unix!() |> DateTime.to_iso8601()
      }
    else
      _ -> missing("no record of main in the land queue")
    end
  end

  defp ledger_at(root) do
    case Orchestrator.list(root) do
      [] ->
        missing("no ledger entry")

      entries ->
        entries |> Enum.map(& &1.inserted_at) |> Enum.max(DateTime) |> DateTime.to_iso8601()
    end
  end

  defp trigger(%{kind: "alert"}), do: "alert"
  defp trigger(%{key: "host_idle:" <> _}), do: "host_idle"
  defp trigger(%{key: "drift:" <> _}), do: "drift"
  defp trigger(%{key: "directive:" <> _}), do: "directive"
  defp trigger(_item), do: nil

  defp cause(%{kind: "alert", data: data}), do: data["cause"] || data["key"]
  defp cause(%{key: "host_idle:" <> _, data: %{"shape" => shape}}), do: "host_idle:#{shape}"
  defp cause(_item), do: nil

  defp mistakes(root) do
    lessons = for r <- Gatehouse.Lessons.read(Gatehouse.Lessons.ledger(root)), do: r.signature

    findings =
      for %{"data" => %{"class" => class}} <- Gatehouse.Events.read(root, kind: "review_finding"),
          do: class

    waste =
      for data <- events(Repository.name(root), "waste"),
          class <- Map.keys(data["classes"] || %{}),
          do: class

    (lessons ++ findings ++ waste)
    |> Enum.frequencies()
    |> Enum.map(fn {shape, count} -> %{"shape" => shape, "count" => count} end)
    |> Enum.sort_by(& &1["shape"])
  end

  defp last(root, kind) do
    case events(root, kind) do
      [] -> nil
      rows -> List.last(rows)
    end
  end

  defp events(repo, kind) do
    Event
    |> Ash.Query.filter(repo_root == ^repo and kind == ^kind)
    |> Ash.Query.sort(seq: :asc)
    |> Ash.read!()
    |> Enum.map(& &1.data)
  end
end
