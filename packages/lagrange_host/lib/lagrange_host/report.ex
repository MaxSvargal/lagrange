defmodule LagrangeHost.Report do
  @moduledoc """
  A host task's result as items, `%{status, item, detail, next}`, printed as the
  `ok|warn|fail ITEM DETAIL` lines or as one JSON object per line (`deployment/FR-096`).
  A failing item carries `next`, the command that moves it forward.
  """
  @moduledoc tier: :internal

  @type item :: %{
          status: String.t(),
          item: String.t(),
          detail: String.t(),
          next: String.t() | nil
        }

  @doc "The options every host task takes besides its own."
  @spec switches() :: keyword()
  def switches, do: [json: :boolean, dry_run: :boolean]

  @doc "An item; a failing one without `next` gets the journal as its next step."
  @spec item(String.t(), String.t(), String.t(), String.t() | nil) :: item()
  def item(status, item, detail, next \\ nil)

  def item("fail", item, detail, nil),
    do: item("fail", item, detail, "mix host.logs --since '1h ago'")

  def item(status, item, detail, next),
    do: %{status: status, item: item, detail: detail, next: next}

  @doc "The items of a host command's `ok|warn|fail ITEM DETAIL` lines; other lines are dropped."
  @spec parse(String.t(), String.t()) :: [item()]
  def parse(output, product) do
    for line <- String.split(output, "\n"),
        [_, status, name, detail] <- [Regex.run(~r/\A(ok|warn|fail) (\S+) ?(.*)\z/, line)],
        do: item(status, name, detail, next(status, name, detail, product))
  end

  @doc """
  The host's status items, then the `trunk` item naming the live commits the deploy remote's
  default branch lacks (`deployment/FR-1944`). `opts` go to `LagrangeHost.Remote.read/5`.
  """
  @spec status(LagrangeHost.config(), Path.t(), String.t() | nil, keyword()) :: [item()]
  def status(config, root, name, opts) do
    items = read(config, root, name, opts)

    with sha when is_binary(sha) <- serving(items),
         {:ok, host} <- LagrangeHost.Inventory.resolve(config, root, name),
         %{} = trunk <-
           LagrangeHost.Trunk.lacking(
             root,
             config.deploy_remote,
             LagrangeHost.trunk_host(config, host.name),
             sha
           ) do
      items ++ [trunk]
    else
      _none -> items
    end
  end

  @doc "The commit the `release` item names as `serving=`, or nil."
  @spec serving([item()]) :: String.t() | nil
  def serving(items) do
    Enum.find_value(items, fn
      %{item: "release", detail: detail} ->
        with [_, sha] <- Regex.run(~r/\bserving=([0-9a-f]{7,64})\b/, detail), do: sha

      _other ->
        nil
    end)
  end

  @doc """
  The host's status items, read over ssh; a status command that fails without a failing
  item adds one. `opts` go to `LagrangeHost.Remote.read/5`.
  """
  @spec read(LagrangeHost.config(), Path.t(), String.t() | nil, keyword()) :: [item()]
  def read(config, root, name, opts) do
    argv = LagrangeHost.host_command(config, :status)

    case LagrangeHost.Remote.read(config, root, name, argv, Keyword.put(opts, :into, "")) do
      {:ok, output, status} ->
        items = parse(output, config.release)

        cond do
          status == 0 or Enum.any?(items, &(&1.status == "fail")) ->
            items

          reader_missing?(output, config.status) ->
            items ++ [reader_missing(config.status)]

          true ->
            items ++
              [item("fail", "status", "the status command exited #{status}", "mix host.status")]
        end

      {:error, message} ->
        Mix.raise(message)
    end
  end

  @doc """
  Whether a host command's output says the status reader at `reader` is not on the host,
  as sudo words it (`deployment/FR-219`).
  """
  @spec reader_missing?(String.t(), Path.t()) :: boolean()
  def reader_missing?(output, reader) do
    name = Regex.escape(Path.basename(reader))
    output =~ ~r/#{name}'?: (command )?not found|#{name}.*No such file/
  end

  @doc "The item that names the missing status reader at `reader`."
  @spec reader_missing(Path.t()) :: item()
  def reader_missing(reader),
    do: item("fail", Path.basename(reader), "#{reader} is not on the host", "mix host.converge")

  @doc "Where a task's own command output goes: the terminal, or stderr under `--json`."
  @spec stream(keyword()) :: Enumerable.t() | Collectable.t()
  def stream(opts), do: if(opts[:json], do: IO.stream(:stderr, :line), else: IO.stream())

  @doc "Prints `items` and raises nothing, whatever their status."
  @spec print([item()], keyword()) :: :ok
  def print(items, opts), do: IO.write(render(items, opts))

  @doc """
  Prints `items` and raises naming the last failing item's next command, if any fails.
  `failure` may set the raise's `:headline`, printed before the named item, and `:exit_status`.
  """
  @spec finish(String.t(), [item()], keyword(), keyword()) :: :ok
  def finish(task, items, opts, failure \\ []) do
    IO.write(render(items, opts))

    case Enum.filter(items, &(&1.status == "fail")) do
      [] ->
        :ok

      failed ->
        last = List.last(failed)

        what =
          if failure[:headline],
            do: "#{failure[:headline]}: #{last.item} #{last.detail}",
            else: last.detail

        Mix.raise("#{task}: #{what}; next: #{last.next}",
          exit_status: Keyword.get(failure, :exit_status, 1)
        )
    end
  end

  @doc """
  Prints what `task` would run on `host`, one item per `{exe, args}` command and one per
  note, and runs none of them.
  """
  @spec dry_run(String.t(), String.t(), [{String.t(), [String.t()]}], keyword(), [String.t()]) ::
          :ok
  def dry_run(task, host, commands, opts, notes \\ []) do
    items =
      [item("plan", "host", host)] ++
        Enum.map(commands, fn {exe, args} ->
          item(
            "plan",
            "command",
            Enum.map_join([exe | args], " ", &LagrangeHost.Remote.shell_word/1)
          )
        end) ++ Enum.map(notes, &item("plan", "note", &1))

    unless opts[:json], do: Mix.shell().info("#{task}: dry run, nothing runs")
    IO.write(render(items, opts))
  end

  defp render(items, opts) do
    if opts[:json] do
      Enum.map_join(items, &(JSON.encode!(&1) <> "\n"))
    else
      lines = Enum.map_join(items, &"#{&1.status} #{&1.item} #{&1.detail}\n")
      nexts = for %{status: "fail", next: next} <- items, do: "next: #{next}\n"
      lines <> Enum.join(nexts)
    end
  end

  defp next("fail", "units", "failed: " <> units, _product),
    do: units |> String.split() |> Enum.map_join("; ", &"mix host.logs #{&1}")

  defp next("fail", "release", _detail, _product), do: "mix host.deploy"
  defp next("fail", "ready", _detail, product), do: "mix host.logs #{product}-ready.service"

  defp next("fail", "backup:" <> signal, _detail, product),
    do: "mix host.logs #{product}-#{signal}.service"

  defp next("fail", "drift", _detail, _product), do: "mix host.converge --check"
  defp next("fail", "sandbox-launch", _detail, _product), do: "mix host.probe"

  defp next("fail", "gateway", detail, _product),
    do: "mix host.logs #{detail |> String.split() |> hd()}"

  defp next("fail", "descriptors:" <> unit, _detail, _product), do: "mix host.logs #{unit}"

  defp next("fail", "sandbox-capacity", _detail, product),
    do: "mix host.logs #{product}@a.service; mix host.logs #{product}@b.service"

  defp next("fail", "volume:" <> name, _detail, _product),
    do: "free space on #{name}, then mix host.status"

  defp next(_status, _item, _detail, _product), do: nil
end
