defmodule Lagrange.Loop.HealthPass.Idle do
  @moduledoc """
  The idle-host part of the health pass (`coding-loop/FR-1947`): while work
  waits (a change a watch could start, a live loop held on a turn wait, an
  open ask, a queued lane), every check host's load is under a quarter of its
  CPUs and the loops run fewer than `idle_agents` agent sessions, with no
  usage refusal for 15 min, for `idle_minutes`, it finds `idle:HOST` for each
  check host naming the top cause. It reads `checkload-HOST.txt` and
  `agents-host.txt` of the collector's directory and keeps each pass's sample
  in `idle-samples.tsv` there.
  """
  @moduledoc tier: :internal

  @type work :: %{n: pos_integer(), what: String.t(), cause: String.t()}

  @doc "The findings of `dir` at `now` for the waiting `work`, its top cause first."
  @spec findings(Path.t() | nil, DateTime.t(), keyword(), [work()], boolean()) :: [map()]
  def findings(nil, _now, _limits, _work, _refused), do: []

  def findings(dir, now, limits, work, refused) do
    hosts = loads(dir)
    agents = agents(dir)

    quiet =
      hosts != [] and is_integer(agents) and agents < limits[:idle_agents] and not refused and
        Enum.all?(hosts, &(&1.load < &1.cores / 4))

    since = if hosts != [], do: sample(dir, now, quiet, limits[:idle_minutes])

    if since && work != [] && DateTime.diff(now, since) >= limits[:idle_minutes] * 60 do
      [top | _] = work
      waits = Enum.map_join(work, "; ", &"#{&1.n} #{&1.what}")
      minutes = div(DateTime.diff(now, since), 60)

      for h <- hosts do
        %{
          key: "idle:" <> h.host,
          cause:
            "#{h.host} idle for #{minutes} min (load #{h.load} of #{h.cores} CPUs, #{agents} agent " <>
              "sessions on the loops host) while work waits: #{waits}; top cause: #{top.cause}",
          evidence: Path.join(dir, "checkload-#{h.host}.txt"),
          act: "clear the top cause so the loops take the waiting work"
        }
      end
    else
      []
    end
  end

  defp loads(dir) do
    for file <- Path.wildcard(Path.join(dir, "checkload-*.txt")),
        "checkload-" <> host <- [Path.basename(file, ".txt")],
        ["load", l, c] <- [file |> File.read!() |> String.split()],
        {load, _} <- [Float.parse(l)],
        {cores, ""} <- [Integer.parse(c)],
        do: %{host: host, load: load, cores: cores}
  end

  defp agents(dir) do
    with {:ok, text} <- File.read(Path.join(dir, "agents-host.txt")),
         ["agents", n] <- String.split(text),
         {count, ""} <- Integer.parse(n) do
      count
    else
      _ -> nil
    end
  end

  # Appends this pass's sample and returns the start of the quiet run it ends, or nil.
  defp sample(dir, now, quiet, minutes) do
    file = Path.join(dir, "idle-samples.tsv")
    keep = DateTime.to_unix(now) - 2 * minutes * 60

    samples =
      case File.read(file) do
        {:ok, text} ->
          for line <- String.split(text, "\n", trim: true),
              [t, q] <- [String.split(line)],
              {at, ""} <- [Integer.parse(t)],
              at >= keep,
              do: {at, q == "1"}

        _ ->
          []
      end

    samples = samples ++ [{DateTime.to_unix(now), quiet}]

    File.write!(
      file,
      Enum.map_join(samples, "", fn {at, q} -> "#{at} #{if q, do: 1, else: 0}\n" end)
    )

    samples
    |> Enum.reverse()
    |> Enum.take_while(&elem(&1, 1))
    |> List.last()
    |> case do
      nil -> nil
      {at, _} -> DateTime.from_unix!(at)
    end
  end
end
