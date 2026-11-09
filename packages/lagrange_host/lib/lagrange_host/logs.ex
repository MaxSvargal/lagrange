defmodule LagrangeHost.Logs do
  @moduledoc """
  The ssh command `host.logs` runs (`deployment/FR-079`), and the journal window
  `host.deploy` reads after a cutover (`deployment/FR-221`). The unit and the time are
  checked before they reach the remote shell.

  A window line counts when journald ranks it warning or worse, or when it carries the
  Elixir logger's `[warning]` or `[error]` or starts `warning:`, as the VM's own
  warnings do. The product's `ops/host_accepted_logs.tsv` holds the lines it accepts,
  one `unit`, `pattern`, `reason` row each; a row with no reason is refused.
  """

  @unit ~r/\A[A-Za-z0-9_.@:\-]+\z/
  @since ~r/\A[0-9A-Za-z :.+\-]+\z/
  @logged ~r/\[(?:warning|error)\]|\A(?:warning|error):/
  @accepted "ops/host_accepted_logs.tsv"

  @type line :: %{unit: String.t(), message: String.t()}
  @type row :: %{unit: String.t(), pattern: Regex.t(), reason: String.t()}

  @spec command(String.t(), String.t() | nil, String.t() | nil) ::
          {:ok, {String.t(), [String.t()]}} | {:error, String.t()}
  def command(ssh, unit, since) do
    with :ok <- check(unit, @unit, "unit"), :ok <- check(since, @since, "--since") do
      remote =
        ["journalctl", "--no-pager"] ++
          if(unit, do: ["-u", unit], else: []) ++
          if(since, do: ["--since", "'" <> since <> "'"], else: [])

      {:ok, {"ssh", [ssh, Enum.join(remote, " ")]}}
    end
  end

  @doc false
  # The units a deploy's window reads: the product's own and those the registered manifests
  # declare (`deployment/FR-276`).
  @spec units(LagrangeHost.config(), Path.t()) :: [String.t()]
  def units(config, root), do: ["#{config.release}*" | LagrangeHost.Playbook.units(config, root)]

  @doc false
  # The journal argv for `units` from `from` to `to`, one JSON object per line.
  @spec window([String.t()], DateTime.t(), DateTime.t()) :: [String.t()]
  def window(units, from, to) do
    ["journalctl", "--no-pager", "--output", "json", "--since", stamp(from), "--until", stamp(to)] ++
      Enum.flat_map(units, &["--unit", &1])
  end

  @doc false
  # The journal's form of `time`, which `command/3` accepts as `--since`.
  @spec stamp(DateTime.t()) :: String.t()
  def stamp(time), do: Calendar.strftime(time, "%Y-%m-%d %H:%M:%S UTC")

  @doc false
  # The warning and error lines of journal JSON `output`; other lines are dropped.
  @spec flagged(String.t()) :: [line()]
  def flagged(output) do
    for text <- String.split(output, "\n"),
        {:ok, %{} = entry} <- [JSON.decode(text)],
        line = %{unit: unit(entry), message: message(entry["MESSAGE"])},
        priority(entry["PRIORITY"]) <= 4 or Regex.match?(@logged, line.message),
        do: line
  end

  @doc false
  # The rows of `ops/host_accepted_logs.tsv` under `root`, or the first row that gives no reason.
  @spec accepted(Path.t()) :: {:ok, [row()]} | {:error, String.t()}
  def accepted(root) do
    path = Path.join(root, @accepted)

    if File.regular?(path) do
      path
      |> File.read!()
      |> String.split("\n")
      |> Enum.with_index(1)
      |> Enum.drop(1)
      |> Enum.reject(fn {text, _n} -> String.trim(text) == "" end)
      |> Enum.reduce_while({:ok, []}, fn {text, n}, {:ok, rows} ->
        case String.split(text, "\t") do
          [unit, pattern, reason] when reason != "" and unit != "" and pattern != "" ->
            {:cont,
             {:ok, [%{unit: unit, pattern: Regex.compile!(pattern), reason: reason} | rows]}}

          _other ->
            {:halt, {:error, "#{@accepted} line #{n} gives no reason: #{inspect(text)}"}}
        end
      end)
      |> then(fn
        {:ok, rows} -> {:ok, Enum.reverse(rows)}
        refused -> refused
      end)
    else
      {:ok, []}
    end
  end

  @doc false
  # `lines` split into those no row of `accepted` matches and the count of those one does.
  @spec unaccepted([line()], [row()]) :: {[line()], non_neg_integer()}
  def unaccepted(lines, accepted) do
    {kept, matched} =
      Enum.split_with(lines, fn line -> not Enum.any?(accepted, &accepts?(&1, line)) end)

    {kept, length(matched)}
  end

  defp accepts?(row, line),
    do: unit_match?(row.unit, line.unit) and Regex.match?(row.pattern, line.message)

  defp unit_match?(pattern, unit) do
    glob = pattern |> Regex.escape() |> String.replace("\\*", ".*")
    Regex.match?(~r/\A#{glob}\z/, unit)
  end

  defp unit(entry), do: entry["_SYSTEMD_UNIT"] || entry["SYSLOG_IDENTIFIER"] || "journal"

  # The journal hands a message that is not UTF-8 as its bytes.
  defp message(bytes) when is_list(bytes),
    do: bytes |> :binary.list_to_bin() |> String.replace_invalid()

  defp message(text) when is_binary(text), do: text
  defp message(_none), do: ""

  defp priority(nil), do: 6
  defp priority(text) when is_binary(text), do: String.to_integer(text)
  defp priority(level) when is_integer(level), do: level

  defp check(nil, _, _), do: :ok

  defp check(value, regex, what) do
    if Regex.match?(regex, value),
      do: :ok,
      else: {:error, "#{what} #{inspect(value)} is not accepted"}
  end
end
