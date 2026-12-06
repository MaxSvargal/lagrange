defmodule Gatehouse.Tests.FlakeLedger do
  @moduledoc """
  The flake ledger (`testing/FR-915`): `gatehouse/flakes.tsv` under the
  checkout's common git directory. One row per test that passed on retry,
  and one `unattributed` row per worker that a settle named in a lane log.
  A failed write is printed and changes nothing.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Catches

  @file_name "flakes.tsv"

  @doc "Appends the rows for the tests of `log` that passed on retry."
  @spec record_passes(Path.t(), String.t(), String.t(), Path.t(), [String.t()]) :: :ok
  def record_passes(root, lane, log, cd, passed) do
    names = test_names(log)
    modules = module_files(log, cd)
    count = length(passed)

    rows =
      for subject <- passed do
        {module, name, file} = subject_row(subject, names, modules)
        row(root, cd, ["test", module, name, file, lane, seed(log), "#{count}"])
      end

    append(root, rows)
  end

  @doc "Appends one `unattributed` row per worker named in `log`."
  @spec record_unattributed(Path.t(), String.t(), String.t(), Path.t()) :: :ok
  def record_unattributed(root, lane, log, cd) do
    workers =
      ~r/^unattributed job: \S+ (\S+) \d+\s*$/m
      |> Regex.scan(log, capture: :all_but_first)
      |> List.flatten()
      |> Enum.uniq()

    rows =
      for worker <- workers do
        file = defining_file(worker, cd)
        row(root, cd, ["unattributed", worker, "-", file, lane, seed(log), "0"])
      end

    append(root, rows)
  end

  defp subject_row(subject, names, modules) do
    case Map.fetch(names, subject) do
      {:ok, {module, name}} -> {module, name, file_of(subject)}
      :error -> {Map.get(modules, subject, "-"), "*", file_of(subject)}
    end
  end

  defp file_of(subject), do: subject |> String.split(":") |> hd()

  defp test_names(log) do
    for [_, name, module, location] <-
          Regex.scan(
            ~r/^\s+\d+\) ((?:test|property) .*) \(([\w.]+)\)\n\s+(\S+_test\.exs:\d+)$/m,
            log
          ),
        into: %{},
        do: {location, {module, name}}
  end

  defp module_files(log, cd) do
    for [_, module] <- Regex.scan(~r/^\s+\d+\) ([\w.]+): failure on setup_all/m, log),
        file <- defining_files(module, cd),
        into: %{},
        do: {file, module}
  end

  defp defining_files(module, cd) do
    case System.cmd("git", ["grep", "-l", "defmodule #{module} do"],
           cd: cd,
           stderr_to_stdout: true
         ) do
      {files, 0} -> String.split(files, "\n", trim: true)
      _ -> []
    end
  end

  defp defining_file(worker, cd) do
    module = String.replace_prefix(worker, "Elixir.", "")
    List.first(defining_files(module, cd)) || "-"
  end

  defp seed(log) do
    case Regex.scan(~r/^(?:Randomized with seed|Running ExUnit with seed:) (\d+)/m, log) do
      [] -> "-"
      found -> found |> List.last() |> List.last()
    end
  end

  defp row(root, cd, [kind, module, name, file, lane, seed, count]) do
    file = if file == "-", do: file, else: Path.relative_to(Path.join(cd, file), root)

    [
      DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601(),
      kind,
      module,
      name,
      file,
      git(root, ["rev-parse", "HEAD:#{file}"]),
      lane,
      seed,
      git(root, ["rev-parse", "--abbrev-ref", "HEAD"]),
      git(root, ["rev-parse", "--short", "HEAD"]),
      count
    ]
    |> Enum.map_join("\t", &clean/1)
  end

  defp clean(field), do: field |> to_string() |> String.replace(~r/[\t\r\n]+/, " ")

  defp git(dir, args) do
    case System.cmd("git", args, cd: dir, stderr_to_stdout: true) do
      {out, 0} -> String.trim(out)
      _ -> "-"
    end
  end

  defp append(_root, []), do: :ok

  defp append(root, rows) do
    with path when is_binary(path) <- Catches.path(root, @file_name),
         :ok <- File.mkdir_p(Path.dirname(path)),
         :ok <- File.write(path, Enum.map_join(rows, &(&1 <> "\n")), [:append]) do
      :ok
    else
      {:error, reason} ->
        Mix.shell().error("flake ledger not written: #{:file.format_error(reason)}")

      nil ->
        :ok
    end
  end
end
