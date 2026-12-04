defmodule Gatehouse.Measured do
  @moduledoc """
  Records a measurement (`gates/FR-023`): the full record goes under its
  heading of `docs/measurements/<year>.md`, and the heading's one
  `MEASURED` line on `docs/agents/measurements.md` is replaced by the
  record's first line.
  """
  @moduledoc tier: :internal

  @page "docs/agents/measurements.md"

  @doc "The measurements page, relative to the project root."
  @spec page() :: String.t()
  def page, do: @page

  @doc """
  Writes `MEASURED <date>: <text>` under `heading` of the year file and
  in place of the page's line under it; `{:error, reason}` naming the
  heading, with no file changed, when the page has no such heading.
  """
  @spec record(Path.t(), String.t(), String.t(), String.t()) :: :ok | {:error, String.t()}
  def record(root, heading, date, text) do
    page = Path.join(root, @page)
    record = "MEASURED #{date}: #{String.trim(text)}"

    with {:ok, %Date{year: year}} <- parse(date),
         {:ok, body} <- read(page),
         lines = String.split(body, "\n"),
         {at, level} when is_integer(at) <- find(lines, heading) || {:missing, heading} do
      year_file = Path.join(root, "docs/measurements/#{year}.md")
      File.mkdir_p!(Path.dirname(year_file))
      File.write!(year_file, add(year_lines(year_file, year), heading, level, record))
      File.write!(page, Enum.join(replace(lines, at, hd(String.split(record, "\n"))), "\n"))
      :ok
    else
      {:missing, heading} -> {:error, "#{@page} has no heading `#{heading}`; no file changed"}
      {:error, reason} -> {:error, reason}
    end
  end

  defp parse(date) do
    case Date.from_iso8601(date) do
      {:ok, date} -> {:ok, date}
      _ -> {:error, "DATE `#{date}` is not YYYY-MM-DD; no file changed"}
    end
  end

  defp read(page) do
    case File.read(page) do
      {:ok, body} -> {:ok, body}
      _ -> {:error, "#{@page} does not exist; no file changed"}
    end
  end

  defp find(lines, heading) do
    Enum.find_value(Enum.with_index(lines), fn {line, at} ->
      case Regex.run(~r/^(#+)\s+(.*?)\s*$/, line) do
        [_, hashes, ^heading] -> {at, String.length(hashes)}
        _ -> nil
      end
    end)
  end

  defp heading?(line), do: String.starts_with?(line, "#")
  defp measured?(line), do: String.starts_with?(line, "MEASURED ")

  defp section_end(lines, at) do
    lines
    |> Enum.drop(at + 1)
    |> Enum.find_index(&heading?/1)
    |> case do
      nil -> length(lines)
      n -> at + 1 + n
    end
  end

  # The page keeps one `MEASURED` line per heading: the first old one is
  # replaced, any other dropped, and a section with none gains it.
  defp replace(lines, at, line) do
    stop = section_end(lines, at)
    {before, rest} = Enum.split(lines, at + 1)
    {section, after_section} = Enum.split(rest, stop - at - 1)

    section =
      case Enum.find_index(section, &measured?/1) do
        nil -> ["", line | section]
        i -> section |> List.replace_at(i, line) |> drop_measured_after(i)
      end

    before ++ section ++ after_section
  end

  defp drop_measured_after(section, i) do
    {head, tail} = Enum.split(section, i + 1)
    head ++ Enum.reject(tail, &measured?/1)
  end

  defp year_lines(path, year) do
    case File.read(path) do
      {:ok, body} -> String.split(body, "\n")
      _ -> ["# Measurements, #{year}", ""]
    end
  end

  defp add(lines, heading, level, record) do
    case find(lines, heading) do
      {at, _} ->
        stop = section_end(lines, at)
        {before, rest} = Enum.split(lines, stop)
        Enum.join(trim_end(before) ++ ["", record, "" | rest], "\n")

      nil ->
        title = String.duplicate("#", level) <> " " <> heading
        Enum.join(trim_end(lines) ++ ["", title, "", record, ""], "\n")
    end
  end

  defp trim_end(lines),
    do: lines |> Enum.reverse() |> Enum.drop_while(&(&1 == "")) |> Enum.reverse()
end
