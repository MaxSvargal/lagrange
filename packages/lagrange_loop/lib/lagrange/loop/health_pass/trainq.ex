defmodule Lagrange.Loop.HealthPass.Trainq do
  @moduledoc """
  The train queue part of the health pass (`coding-loop/FR-1671`): the
  `trainq.txt` the loop host's collector writes (`deployment/FR-1625`). It
  finds a queue unit that is not active, a repository whose queued entries
  wait with no train for over `trainq_idle_minutes`, and a `RED` or
  `HOTFIX-RED` line older than `trainq_red_minutes` (and younger than
  `trainq_red_hours`) that no later line of its repository follows up.
  """
  @moduledoc tier: :internal

  @hotfix_follow ~w(HOTFIX HOTFIX-GREEN LANDED)

  @doc "The findings of the collector's directory `dir` at `now`, `nil` for none."
  @spec findings(Path.t() | nil, DateTime.t(), keyword()) :: [map()]
  def findings(nil, _now, _limits), do: []

  def findings(dir, now, limits) do
    file = Path.join(dir, "trainq.txt")

    case File.read(file) do
      {:ok, text} -> text |> parse() |> check(file, now, limits)
      {:error, _} -> []
    end
  end

  @doc "The entries queued in `dir`'s `trainq.txt` over every repository, 0 for none."
  @spec queued(Path.t() | nil) :: non_neg_integer()
  def queued(nil), do: 0

  def queued(dir) do
    case File.read(Path.join(dir, "trainq.txt")) do
      {:ok, text} ->
        text
        |> parse()
        |> Map.fetch!(:repos)
        |> Enum.map(&String.to_integer(&1["queued"] || "0"))
        |> Enum.sum()

      {:error, _} ->
        0
    end
  end

  defp parse(text) do
    {head, events} =
      case String.split(text, ~r/^events\n/m, parts: 2) do
        [head, events] -> {head, events}
        [head] -> {head, ""}
      end

    Enum.reduce(
      String.split(head, "\n", trim: true),
      %{state: nil, unit: nil, repos: [], events: lines(events)},
      fn
        "state " <> path, acc -> %{acc | state: path}
        "unit " <> rest, acc -> %{acc | unit: String.split(rest)}
        "repo " <> rest, acc -> %{acc | repos: acc.repos ++ [repo(rest)]}
        _, acc -> acc
      end
    )
  end

  defp repo(rest) do
    [name | pairs] = String.split(rest)

    Map.new(pairs, &(&1 |> String.split("=", parts: 2) |> List.to_tuple()))
    |> Map.put("name", name)
  end

  defp lines(events) do
    for line <- String.split(events, "\n", trim: true), event = event(line), do: event
  end

  defp event(line) do
    with [ts | rest] <- String.split(line, " ", parts: 2),
         {:ok, at, _} <- DateTime.from_iso8601(ts) do
      {repo, body} =
        case rest do
          ["resher: " <> body] -> {"resher", body}
          ["lagrange: " <> body] -> {"lagrange", body}
          [body] -> {"lagrange", body}
          [] -> {"lagrange", ""}
        end

      words = String.split(body)
      %{at: at, repo: repo, word: List.first(words), words: Enum.map(words, &bare/1), line: line}
    else
      _ -> nil
    end
  end

  defp bare(word), do: String.trim(word, ":[],")

  defp check(state, file, now, limits) do
    unit(state, file) ++ idle(state, file, now, limits) ++ reds(state, file, now, limits)
  end

  defp unit(%{unit: [_name, "active"]}, _file), do: []

  defp unit(%{unit: [name, active]}, file) do
    [
      %{
        key: "trainq:unit",
        cause: "the train queue unit #{name} is #{active}, not active",
        evidence: file,
        act:
          "read `journalctl -u #{name}`; a daemon started by hand holds daemon2.flock: stop it and `systemctl start #{name}`"
      }
    ]
  end

  defp unit(_state, _file), do: []

  defp idle(state, file, now, limits) do
    for r <- state.repos,
        queued = String.to_integer(r["queued"] || "0"),
        queued > 0,
        Enum.all?(~w(flight next half), &(r[&1] == "none")),
        r["culprit"] == "0",
        {oldest, ""} <- [Integer.parse(r["oldest"] || "-")],
        minutes = div(DateTime.to_unix(now) - oldest, 60),
        minutes > limits[:trainq_idle_minutes] do
      paused = r["paused"] == "1"
      pause = Path.join(repo_dir(state.state, r["name"]), "pause")

      %{
        key: "trainq:idle:" <> r["name"],
        cause:
          "#{queued} entries of #{r["name"]} queued, the oldest for #{minutes} min, and no train formed" <>
            if(paused, do: " (paused)", else: ""),
        evidence: file,
        act:
          if(paused,
            do: "remove #{pause} once the pause is over",
            else:
              "read `trainq.sh status` and the NOFORM lines of the events log; start the unit again if it hangs"
          )
      }
    end
  end

  defp repo_dir(state, "lagrange"), do: state || "."
  defp repo_dir(state, repo), do: Path.join(state || ".", repo)

  defp reds(state, file, now, limits) do
    events = Enum.with_index(state.events)

    for {e, i} <- events,
        e.word in ["RED", "HOTFIX-RED"],
        age = DateTime.diff(now, e.at),
        age > limits[:trainq_red_minutes] * 60,
        age < limits[:trainq_red_hours] * 3600,
        name = e.words |> Enum.at(1) |> trim_colon(),
        is_binary(name),
        later = for({l, j} <- events, j > i, l.repo == e.repo, do: l),
        not followed?(e.word, name, later) do
      %{
        key: "trainq:red:#{e.repo}:#{name}",
        cause: "#{e.word} #{name} of #{e.repo} #{div(age, 60)} min ago has no follow-up line",
        evidence: "#{file}: #{String.slice(e.line, 0, 300)}",
        act: act(e.word, name, state.state, e.repo)
      }
    end
  end

  # RED and HOTFIX-RED lines write "NAME:", the lines that follow them write "NAME".
  defp trim_colon(word) when is_binary(word), do: String.trim_trailing(word, ":")
  defp trim_colon(word), do: word

  defp act("HOTFIX-RED", name, state, repo),
    do:
      "open the fix-forward lane of #{Path.join([repo_dir(state, repo), "fixforward", name <> ".item"])} and land it; never revert"

  defp act("RED", name, _state, _repo),
    do:
      "decide the entries #{name} held: a fix lane and `trainq.sh add`, a supersede, or a requeue"

  defp followed?("HOTFIX-RED", _name, later), do: Enum.any?(later, &(&1.word in @hotfix_follow))

  defp followed?("RED", name, later) do
    {held, rest} =
      Enum.split_with(later, &(&1.word == "HELD-RED" and Enum.at(&1.words, 1) == name))

    branches = for h <- held, b = Enum.at(h.words, 3), is_binary(b), do: b
    keys = [name | branches]

    Enum.any?(rest, fn l ->
      l.word != "HELD-RED" and Enum.any?(keys, &(&1 in Enum.drop(l.words, 1)))
    end)
  end
end
