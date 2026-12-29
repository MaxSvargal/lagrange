defmodule Lagrange.Loop.CheckinSources do
  @moduledoc """
  The host's records a check-in reads beside the loop's own
  (`coding-loop/FR-12412`): the lane reports, the lane queue, the verdict stream,
  the mirrors and the seat queue of each mirror's repository on this host
  (`coding-loop/FR-12421`). It asks no other host. A record that is not set up is
  left out; one that does not read is a row of `unread`.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Git, LaneReports, Spawn, Verdicts}

  @hosts %{"converge" => "loop host", "deploy" => "staging"}
  @full "green-full"
  @seats_ms 30_000

  @doc """
  The sections `hand_backs`, `lane_queue`, `hosts`, `full_checks`, `seats` and
  `unread`.
  Options: `:mirrors` (bare repositories), `:lane_reports` (a directory),
  `:lane_queue` and `:verdicts` (files), `:lane_gate` (the gate entry, default
  `lagrange-lane-gate`).
  """
  @spec read(keyword()) :: %{String.t() => [term()]}
  def read(opts) do
    {mains, lost} = mains(opts[:mirrors] || [])
    {back, back_lost} = hand_backs(opts[:lane_reports], mains)
    {queue, queue_lost} = lane_queue(opts[:lane_queue])
    {rows, rows_lost} = verdicts(opts[:verdicts] || Verdicts.path())
    {seats, seats_lost} = seats(opts[:lane_gate] || "lagrange-lane-gate", opts[:mirrors] || [])

    %{
      "hand_backs" => back,
      "lane_queue" => queue,
      "hosts" => hosts(rows, mains),
      "full_checks" => full_checks(rows),
      "seats" => seats,
      "unread" => lost ++ back_lost ++ queue_lost ++ rows_lost ++ seats_lost
    }
  end

  defp mains(mirrors) do
    {read, lost} =
      mirrors
      |> Enum.map(&{&1, bare(&1, ["rev-parse", "--verify", "-q", "refs/heads/main"])})
      |> Enum.split_with(&match?({_mirror, {:ok, _}}, &1))

    {for({mirror, {:ok, sha}} <- read, do: {mirror, sha}),
     for({mirror, _} <- lost, do: unread("mirror", mirror, "no main"))}
  end

  defp hand_backs(nil, _mains), do: {[], []}
  defp hand_backs(dir, []), do: {[], [unread("lane reports", dir, "no mirror to compare with")]}

  defp hand_backs(dir, mains) do
    case LaneReports.hand_backs(dir) do
      {:ok, rows, 0} ->
        {open(rows, mains), []}

      {:ok, rows, n} ->
        {open(rows, mains), [unread("lane reports", dir, "#{n} reports do not read")]}

      {:error, reason} ->
        {[], [unread("lane reports", dir, reason)]}
    end
  end

  defp open(rows, mains) do
    wanted = MapSet.new(rows, fn {_name, sha} -> String.slice(sha, 0, 7) end)

    held =
      for {mirror, main} <- mains,
          {:ok, text} <- [bare(mirror, ["rev-list", main])],
          commit <- String.split(text, "\n", trim: true),
          short = binary_part(commit, 0, 7),
          short in wanted,
          reduce: %{},
          do: (held -> Map.update(held, short, [commit], &[commit | &1]))

    for {name, sha} <- rows,
        not Enum.any?(held[String.slice(sha, 0, 7)] || [], &String.starts_with?(&1, sha)),
        do: %{"lane" => name, "commit" => sha}
  end

  defp lane_queue(nil), do: {[], []}

  defp lane_queue(file) do
    case File.read(file) do
      {:ok, text} ->
        {for(
           line <- String.split(text, "\n"),
           [name | _] <- [String.split(line)],
           not String.starts_with?(name, "#"),
           do: name
         ), []}

      {:error, reason} ->
        {[], [unread("lane queue", file, reason)]}
    end
  end

  defp seats(gate, mirrors) do
    path = String.to_charlist(Lagrange.Env.get("PATH", ""))

    read =
      for found when is_list(found) <- [:os.find_executable(String.to_charlist(gate), path)],
          mirror <- mirrors,
          repo = Path.basename(mirror, ".git"),
          do: seat_queue(List.to_string(found), repo)

    {for({:ok, row} <- read, do: row), for({:error, row} <- read, do: row)}
  end

  defp seat_queue(exe, repo) do
    {out, status} =
      Spawn.cmd(exe, [repo, "queue", "--json"], deadline: @seats_ms, stderr_to_stdout: true)

    case {status, JSON.decode(out)} do
      {0, {:ok, %{"holders" => _, "waiting" => _} = row}} ->
        {:ok, row}

      _ ->
        if status == 2 and out =~ "has no lane-gate seats",
          do: :none,
          else: {:error, unread("seat queue", repo, seat_reason(out, status))}
    end
  end

  defp seat_reason(out, status) do
    line = out |> String.split("\n") |> hd() |> String.slice(0, 200)
    "exit #{status}: #{line}"
  end

  defp verdicts(path) do
    case Verdicts.of_gates(path, [@full | Map.keys(@hosts)]) do
      {:ok, rows} -> {rows, []}
      {:error, :enoent} -> {[], []}
      {:error, reason} -> {[], [unread("verdicts", path, reason)]}
    end
  end

  defp hosts(rows, mains) do
    for {{gate, repo}, rows} <- by_gate(rows), host = @hosts[gate] do
      last = List.last(rows)
      runs = rows |> Enum.reverse() |> Enum.find(&Verdicts.passed?/1)

      %{
        "host" => host,
        "repo" => repo,
        "commit" => runs && runs["commit"],
        "behind" => runs && behind(repo, runs["commit"], mains),
        "last" => Map.take(last, ~w(commit status ended_at))
      }
    end
  end

  defp behind(repo, commit, mains) do
    with {mirror, main} <- Enum.find(mains, &(Path.basename(elem(&1, 0), ".git") == repo)),
         {:ok, count} <- bare(mirror, ["rev-list", "--count", "#{commit}..#{main}"]),
         {behind, ""} <- Integer.parse(count) do
      behind
    else
      _ -> nil
    end
  end

  defp full_checks(rows) do
    for {{@full, _repo}, rows} <- by_gate(rows),
        do: rows |> List.last() |> Map.take(~w(repo commit status failed ended_at))
  end

  defp by_gate(rows), do: rows |> Enum.group_by(&{&1["gate"], &1["repo"]}) |> Enum.sort()

  defp unread(source, path, reason),
    do: %{"source" => source, "path" => path, "reason" => to_string(reason)}

  defp bare(mirror, args), do: Git.run(mirror, ["--git-dir=." | args])
end
