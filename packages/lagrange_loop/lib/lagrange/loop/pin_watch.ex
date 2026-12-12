defmodule Lagrange.Loop.PinWatch do
  @moduledoc """
  The watch's pin step (`coding-loop/FR-625`, `coding-loop/FR-626`,
  `coding-loop/FR-10014`, `coding-loop/FR-10015`): for each pin the estate
  declares for the checkout's repository, reads the target the pin's raise
  mode follows on the dependency's internal mirror, keeps the read in
  `lagrange/pins.json` under the common git directory, starts one raise per
  dependency of a pin not marked `manual` whose target moved past it, and
  keeps one `pin-lag:DEP` item while such a pin is behind for over an hour.
  `lines/1` and `json/1` are the pins of `mix lagrange.loop status`.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Config, Git, Inbox, Pin, PinRaise}
  alias Lagrange.Loop.Store.Event

  @lag_s 3600

  @doc """
  One pass at `root`'s base `base`. Options: `:start` (`fn dep, target ->
  any end`), `:live` (`fn dep -> boolean end`, whether a started raise's
  process still runs, default true) and `:now`. The raises started and the
  reasons of the pins that could not be read.
  """
  @spec tick(Path.t(), String.t(), keyword(), keyword()) :: %{
          started: [{String.t(), String.t()}],
          reasons: [String.t()]
        }
  def tick(root, base, config, opts) do
    case declared(root) do
      {:ok, []} ->
        %{started: [], reasons: []}

      {:ok, pins} ->
        lock = text(Git.run(root, ["show", base <> ":mix.lock"]))
        now = DateTime.to_unix(opts[:now] || DateTime.utc_now())
        reads = Enum.map(pins, &read(root, &1, lock, now))
        write(root, reads)
        lag(root, config, reads, now)
        live = opts[:live] || fn _dep -> true end

        %{
          started: for(r <- reads, start?(root, r, live), do: start(root, r, opts[:start])),
          reasons: for(%{error: e} = r <- reads, e, do: "pin #{r.dep}: #{e}")
        }

      {:error, message} ->
        %{started: [], reasons: [message]}
    end
  end

  @doc "The pins the estate declares for `root`'s repository: dependency, mode and mirror URL."
  @spec declared(Path.t()) :: {:ok, [map()]} | {:error, String.t()}
  def declared(root) do
    case Gatehouse.Estate.locate(root) do
      {:ok, %{estate: estate, repo: repo}} when is_binary(repo) ->
        pins =
          for {dep, mode} <- Enum.sort(estate.repos[repo].pins),
              do: %{dep: dep, mode: mode, mirror: get_in(estate.repos, [dep, :mirror_url])}

        {:ok, pins}

      {:error, message} ->
        {:error, message}

      _ ->
        {:ok, []}
    end
  end

  defp text({:ok, text}), do: text
  defp text(_), do: nil

  defp read(root, %{dep: dep, mode: mode, mirror: mirror}, lock, now) do
    read = %{dep: dep, mode: mode, read_at: now, error: nil, behind: nil, oldest: nil}

    with {:ok, {url, pinned}} <- locked(lock, dep),
         read = Map.put(read, :pinned, pinned),
         url = mirror || url,
         {:ok, heads} <- PinRaise.heads(root, url),
         ref = PinRaise.followed(heads, mode),
         read = Map.put(read, :ref, ref),
         target when is_binary(target) <- heads[ref] || {:error, "#{url} has no #{ref}"},
         dir = objects(root, dep),
         :ok <- fetched(dir, url, [target, pinned]) do
      times = commit_times(dir, pinned <> ".." <> target)

      Map.merge(read, %{
        target: target,
        behind: length(times),
        oldest: Enum.min(times, fn -> nil end),
        ahead: target != pinned and Git.ancestor?(dir, pinned, target)
      })
    else
      {:error, why} -> Map.put(read, :error, "the target could not be read: #{why}")
    end
  end

  defp locked(lock, dep) do
    case Pin.git(lock, dep) do
      nil -> {:error, "mix.lock pins #{dep} by no git ref"}
      pin -> {:ok, pin}
    end
  end

  # The dependency's own checkout holds its objects when there is one.
  defp objects(root, dep) do
    deps = Path.join([root, "deps", dep])
    if File.exists?(Path.join(deps, ".git")), do: deps, else: root
  end

  defp fetched(dir, url, shas) do
    case Enum.filter(shas, &(Git.commit(dir, &1) == nil)) do
      [] ->
        :ok

      missing ->
        case Git.run(dir, ["fetch", "-q", "--no-tags", url | missing]) do
          {:ok, _} -> :ok
          {:error, {_, out}} -> {:error, String.trim(out)}
        end
    end
  end

  defp commit_times(dir, range) do
    case Git.run(dir, ["log", "--format=%ct", range]) do
      {:ok, out} -> out |> String.split("\n", trim: true) |> Enum.map(&String.to_integer/1)
      {:error, _} -> []
    end
  end

  defp start?(root, read, live) do
    read.mode != :manual and read.error == nil and read.ahead and
      not running?(root, read.dep, live) and not tried?(root, read) and
      not lane?(root, read)
  end

  defp running?(root, dep, live) do
    last =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "pin_raise" and data[:dep] == ^dep)
      |> Ash.read!()
      |> List.last()

    match?(%{data: %{"state" => "started"}}, last) and live.(dep)
  end

  # platform/FR-317 D5: a red target is not raised again; a land that lost its lease is.
  defp tried?(root, read) do
    Enum.any?(
      Inbox.rows(root),
      &(&1.key == "pin-raise:" <> read.dep and &1.data["target"] == read.target and
          &1.data["step"] != "land")
    )
  end

  defp lane?(root, %{dep: dep, target: target}) do
    name = "pin-#{dep}-#{String.slice(target, 0, 8)}"
    intake = Config.load(root)[:land][:intake]

    Git.commit(root, "refs/heads/lane/" <> name) != nil or
      (is_binary(intake) and
         match?(
           {:ok, out} when out != "",
           Git.run(root, ["ls-remote", "origin", "refs/heads/#{intake}#{name}"])
         ))
  end

  defp start(root, %{dep: dep, target: target}, start) do
    PinRaise.record(root, dep, "started", %{"target" => target})
    start.(dep, target)
    {dep, target}
  end

  defp lag(root, config, reads, now) do
    open = Map.new(Inbox.rows(root), &{&1.key, &1})

    wanted =
      Enum.flat_map(reads, fn read ->
        key = "pin-lag:" <> read.dep

        cond do
          read.mode == :manual -> []
          read.error != nil -> if item = open[key], do: [Map.from_struct(item)], else: []
          read.behind > 0 and now - read.oldest > @lag_s -> [lag_item(root, key, read, now)]
          true -> []
        end
      end)

    for item <- Inbox.sync(root, "pin-lag:", wanted), do: Inbox.announce(root, config, item)
    :ok
  end

  defp lag_item(root, key, read, now) do
    age = age(now - read.oldest)

    %{
      kind: "pin_lag",
      addressee: "orchestrator",
      key: key,
      reason:
        "the pin of #{read.dep} at #{read.pinned} is #{read.behind} commits behind " <>
          "#{read.ref} #{read.target} (#{read.mode}), behind for #{age}",
      evidence: "mix lagrange.loop status of #{root}, its pin #{read.dep} line",
      data: %{"dep" => read.dep, "pinned" => read.pinned, "target" => read.target}
    }
  end

  defp age(s) when s >= 3600, do: "#{div(s, 3600)} h"
  defp age(s), do: "#{div(max(s, 0), 60)} min"

  defp file(root) do
    case Git.run(root, ["rev-parse", "--path-format=absolute", "--git-common-dir"]) do
      {:ok, common} -> Path.join([common, "lagrange", "pins.json"])
      {:error, _} -> Path.join(root, ".lagrange-pins.json")
    end
  end

  defp write(root, reads) do
    file = file(root)
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, JSON.encode!(Enum.map(reads, &Map.update!(&1, :mode, fn m -> "#{m}" end))))
  end

  @doc """
  The pins of `root` for `status --json`: one map per declared pin from the
  watch's last read, with the state of its raise.
  """
  @spec json(Path.t()) :: [map()]
  def json(root) do
    root = Path.expand(root)

    reads =
      case File.read(file(root)) do
        {:ok, text} -> Map.new(JSON.decode!(text), &{&1["dep"], &1})
        _ -> %{}
      end

    pins =
      case declared(root) do
        {:ok, pins} -> pins
        {:error, _} -> []
      end

    now = System.os_time(:second)
    items = Map.new(Inbox.rows(root), &{&1.key, &1})

    for %{dep: dep, mode: mode} <- pins do
      read = reads[dep] || %{}
      item = items["pin-raise:" <> dep]

      %{
        "dep" => dep,
        "mode" => "#{mode}",
        "pinned" => read["pinned"] || Pin.of(text(File.read(Path.join(root, "mix.lock"))), dep),
        "target_ref" => read["ref"],
        "target" => read["target"],
        "behind" => read["behind"],
        "behind_s" => if(read["oldest"], do: now - read["oldest"], else: 0),
        "read_at" => read["read_at"] && DateTime.to_iso8601(DateTime.from_unix!(read["read_at"])),
        "error" => read["error"],
        "raising" => running?(root, dep, fn _ -> true end),
        "failed_step" => item && item.data["step"],
        "failed_target" => item && item.data["target"]
      }
    end
  end

  @doc "The pin lines of `mix lagrange.loop status`, one per declared pin."
  @spec lines(Path.t()) :: String.t()
  def lines(root) do
    case json(root) do
      [] -> ""
      pins -> Enum.map_join(pins, "", &(line(&1) <> "\n")) <> "\n"
    end
  end

  defp line(pin) do
    short = &String.slice(&1 || "none", 0, 8)
    head = "pin #{pin["dep"]}: #{short.(pin["pinned"])}, "
    mode = " (#{pin["mode"]})"

    body =
      cond do
        pin["read_at"] == nil ->
          "target never read" <> mode

        pin["error"] ->
          "target not read at #{pin["read_at"]}: #{pin["error"]}" <> mode

        pin["behind"] == 0 ->
          "at #{pin["target_ref"]}#{mode}, read #{pin["read_at"]}"

        true ->
          "#{pin["behind"]} commits behind #{pin["target_ref"]} #{short.(pin["target"])}" <>
            "#{mode}, behind for #{age(pin["behind_s"])}, read #{pin["read_at"]}"
      end

    head <> body <> raise_state(pin, short)
  end

  defp raise_state(%{"raising" => true}, _short), do: "; a raise runs"

  defp raise_state(%{"failed_step" => step} = pin, short) when is_binary(step),
    do: "; the raise to #{short.(pin["failed_target"])} failed at #{step}"

  defp raise_state(_pin, _short), do: ""
end
