defmodule Gatehouse.Tests.QuarantineLedger do
  @moduledoc """
  The quarantine's owner and evidence (`testing/FR-1084`, design D3 and
  D9): an owner naming an archived change is no owner, each new tag is one
  `quarantined` event keyed by the test key, owner and expiry, and a tag
  whose test has no `flake` event is warned on, never refused.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Events
  alias Gatehouse.Tests.Flake

  @archive "openspec/changes/archive"
  @describe_line ~r/^(\s*)describe\s+"((?:[^"\\]|\\.)*)"/

  @doc "Whether `owner` names a change archived under `root`."
  @spec archived?(Path.t(), String.t()) :: boolean()
  def archived?(root, owner) do
    case File.ls(Path.join(root, @archive)) do
      {:ok, names} ->
        Enum.any?(names, &(&1 == owner or &1 =~ ~r/\A\d{4}-\d{2}-\d{2}-#{Regex.escape(owner)}\z/))

      {:error, _} ->
        false
    end
  end

  @doc "Why a tag owned by the archived change `owner` is refused."
  @spec archived_detail(String.t()) :: String.t()
  def archived_detail(owner),
    do:
      "quarantined by #{owner}, a change already archived; " <>
        "name an open change or a person, or release the test"

  @doc """
  Appends a `quarantined` event, expiring `days` after the tag's date, for
  each test of `tags` (under the suite `dir`) not yet recorded with that
  owner and expiry in the events of `root`, and prints a warning for each
  test with no `flake` event.
  """
  @spec record(Path.t(), Path.t(), [map()], pos_integer()) :: :ok
  def record(_root, _dir, [], _days), do: :ok

  def record(root, dir, tags, days) do
    events = Events.read(root, with_test: true)

    flaked =
      for %{"kind" => "flake", "data" => %{"test" => t}} <- events, into: MapSet.new(), do: t

    recorded =
      for %{"kind" => "quarantined", "data" => d} <- events,
          into: MapSet.new(),
          do: {d["test"], d["owner"], d["expiry"]}

    for tag <- tags, test <- tag.tests do
      key = Flake.key(dir, Path.join(dir, tag.file), full_name(dir, tag.file, test))
      owner = Events.key(tag.owner)
      expiry = Date.to_iso8601(Date.add(tag.date, days))

      unless MapSet.member?(recorded, {key, owner, expiry}) do
        data = %{"test" => key, "owner" => owner, "expiry" => expiry}

        with {:error, line} <- Events.append(root, "quarantined", data, source: "quarantine"),
             do: Mix.shell().error(line)
      end

      unless MapSet.member?(flaked, key) do
        Mix.shell().info(
          "quarantine: warning: #{tag.file}:#{tag.line} \"#{test.name}\" has no flake event; " <>
            "a quarantine needs the flake it answers"
        )
      end
    end

    :ok
  end

  # ExUnit's full name: "test", the enclosing describe's name, the test's.
  defp full_name(dir, file, test) do
    lines = dir |> Path.join(file) |> File.read!() |> String.split("\n")

    case describe(lines, test.from) do
      nil -> "test #{test.name}"
      group -> "test #{group} #{test.name}"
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
end
