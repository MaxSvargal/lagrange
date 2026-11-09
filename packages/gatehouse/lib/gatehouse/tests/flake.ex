defmodule Gatehouse.Tests.Flake do
  @moduledoc """
  The flake ledger's test key and writer (`testing/FR-1083`, design D1
  and D2). A test is keyed `<app>/<path relative to the app>:<hash>`, the
  app being the directory of the nearest `mix.exs` and the hash the first
  12 hex of SHA-256 over the full ExUnit test name; the name stays out of
  the event. A key must fit the 80 bytes with no whitespace that an event
  value may hold (`verification/FR-1128`): when it does not, the path
  gives way to `~` and its own 12-hex hash, and when it still does not,
  the app name gives way the same way. `app?/2` and `file/2` read both
  forms back.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Events

  @max_key 80
  @describe_line ~r/^(\s*)describe\s+"((?:[^"\\]|\\.)*)"/

  @doc "The test key of the test named `name` in `file`, an app under `root`."
  @spec key(Path.t(), Path.t(), atom() | String.t()) :: String.t()
  def key(root, file, name) do
    root = Path.expand(root)
    file = Path.expand(file, root)
    app = app_dir(Path.dirname(file), root)
    path = Path.relative_to(file, app)
    {app, test} = {Path.basename(app), hash(to_string(name))}

    Enum.find(["#{app}/#{path}:#{test}", "#{app}/~#{hash(path)}:#{test}"], &fits?/1) ||
      "~#{hash(app)}/~#{hash(path)}:#{test}"
  end

  defp fits?(key), do: byte_size(key) <= @max_key and not String.match?(key, ~r/\s/u)

  @doc "Whether the app part of a key, a name or `~<hash>`, names the app directory `dir`."
  @spec app?(Path.t(), String.t()) :: boolean()
  def app?(dir, "~" <> digest), do: hash(Path.basename(dir)) == digest
  def app?(dir, app), do: Path.basename(dir) == app

  @doc """
  Appends one `flake` event from `source` for each `{test key, data}` in
  `flakes` to the events of the checkout at `root`. It never raises: an
  unwritten event is printed to standard error, so recording cannot
  change the outcome of the run that observed the flake.
  """
  @spec record(Path.t(), String.t(), [{String.t(), map()}]) :: :ok
  def record(root, source, flakes) do
    for {test, data} <- flakes do
      with {:error, line} <-
             Events.append(root, "flake", Map.put(data, "test", test),
               source: source,
               test: Events.below_tmp?(root)
             ),
           do: IO.puts(:stderr, line)
    end

    :ok
  rescue
    error -> IO.puts(:stderr, "flake not recorded: #{Exception.message(error)}")
  end

  @doc """
  ExUnit's full name of the test `name` declared at `line` of the file at
  `path`: `test`, the enclosing `describe`'s name, the test's.
  """
  @spec full_name(Path.t(), pos_integer(), String.t()) :: String.t()
  def full_name(path, line, name) do
    lines = path |> File.read!() |> String.split("\n")

    case describe(lines, line) do
      nil -> "test #{name}"
      group -> "test #{group} #{name}"
    end
  end

  defp describe(lines, from) do
    indexed = Enum.with_index(lines, 1)

    indexed
    |> Enum.take(from - 1)
    |> Enum.reverse()
    |> Enum.find_value(fn {text, n} ->
      with [_, indent, name] <- Regex.run(@describe_line, text),
           close = ~r/^#{indent}end\b/,
           ends = Enum.find_value(Enum.drop(indexed, n), fn {l, i} -> l =~ close && i end),
           true <- ends == nil or ends > from do
        name
      else
        _ -> nil
      end
    end)
  end

  @doc """
  The file under the app directory `dir` that a key's path part names: the
  path itself, or for `~<hash>` the tracked test file whose path relative
  to `dir` hashes to it. `nil` when none does.
  """
  @spec file(Path.t(), String.t()) :: Path.t() | nil
  def file(dir, "~" <> digest) do
    case System.cmd("git", ["ls-files", "--", "*_test.exs"], cd: dir, stderr_to_stdout: true) do
      {out, 0} ->
        out
        |> String.split("\n", trim: true)
        |> Enum.find_value(&(hash(&1) == digest and Path.join(dir, &1)))

      _ ->
        nil
    end
  end

  def file(dir, path) do
    file = Path.join(dir, path)
    if File.regular?(file), do: file
  end

  defp app_dir(dir, root) do
    cond do
      File.regular?(Path.join(dir, "mix.exs")) -> dir
      dir == root or Path.dirname(dir) == dir -> root
      true -> app_dir(Path.dirname(dir), root)
    end
  end

  defp hash(text),
    do: :crypto.hash(:sha256, text) |> Base.encode16(case: :lower) |> binary_part(0, 12)
end
