defmodule Gatehouse.Tests.Flake do
  @moduledoc """
  The flake ledger's test key and writer (`testing/FR-1083`, design D1
  and D2). A test is keyed `<app>/<path relative to the app>:<hash>`, the
  app being the directory of the nearest `mix.exs` and the hash the first
  12 hex of SHA-256 over the full ExUnit test name; the name stays out of
  the event. A key over the 80 bytes an event key may hold puts the
  path's own 12-hex hash after a `~` in place of the path.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Events

  @max_key 80

  @doc "The test key of the test named `name` in `file`, an app under `root`."
  @spec key(Path.t(), Path.t(), atom() | String.t()) :: String.t()
  def key(root, file, name) do
    root = Path.expand(root)
    file = Path.expand(file, root)
    app = app_dir(Path.dirname(file), root)
    path = Path.relative_to(file, app)
    key = "#{Path.basename(app)}/#{path}:#{hash(to_string(name))}"

    if byte_size(key) > @max_key or String.match?(key, ~r/\s/u),
      do: "#{Path.basename(app)}/~#{hash(path)}:#{hash(to_string(name))}",
      else: key
  end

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
