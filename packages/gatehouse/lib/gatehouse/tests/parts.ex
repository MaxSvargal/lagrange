defmodule Gatehouse.Tests.Parts do
  @moduledoc """
  A selection planned longer than the time left before `GATEHOUSE_RERUNS_UNTIL` says so before
  its first lane starts and is cut by recorded file times into parts that each fit: one runs
  here, one on each other host's seat with room (testing/FR-12281).
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun.{Remote, Route, Seat}
  alias Gatehouse.Tests.Lanes

  @step "test.affected"
  # One argument of the ssh command line holds at most 128 KB.
  @names_bytes 100_000
  @sendable ~r{\A[A-Za-z0-9._/-]+\z}
  @beat_ms 60_000

  @type cut :: %{here: [String.t()], parts: [{Remote.seat(), [String.t()]}]}

  @doc """
  The parts of `selection`, planned as `:gatehouse_queue_plan` says; nil when the plan fits the
  time left, when there is no such time, or when no seat takes a part.
  """
  @spec cut(map(), Path.t(), keyword()) :: cut() | nil
  def cut(selection, root, opts \\ []) do
    plan = Process.get(:gatehouse_queue_plan)
    until = Lanes.reruns_until()

    if until && plan do
      left = max(until * 1000 - System.os_time(:millisecond), 0)
      need = round(plan.wall_ms * plan.load_factor)
      if need > left, do: cut(selection, root, plan, {need, left}, opts)
    end
  end

  defp cut(selection, root, plan, {need, left}, opts) do
    head =
      "  longer than the wall: about #{s(need)} s of wall time by the recorded times, " <>
        "#{s(left)} s left before GATEHOUSE_RERUNS_UNTIL"

    {seats, refused} = seats(root, opts)
    scale = plan.total_ms / max(plan.files |> Map.values() |> Enum.sum(), 1)
    time = &((Map.get(plan.files, &1, 0) * scale) |> round())

    here = %{seat: :here, room: left * plan.cap / plan.load_factor, most: left / plan.load_factor}
    bins = [here | Enum.map(seats, &bin(&1, plan.cap, left))]

    {bins, over} =
      selection.tests
      |> Enum.sort_by(&{Map.get(selection.ranks, &1, 0), -time.(&1)})
      |> Enum.reduce({Enum.map(bins, &Map.merge(&1, %{files: [], ms: 0, bytes: 0})), []}, fn
        file, {bins, over} -> place(bins, over, file, time.(file))
      end)

    [%{files: files} | parts] = bins
    parts = for %{files: [_ | _]} = part <- parts, do: part

    Mix.shell().info(head <> "; " <> said(parts, files, over, refused))
    if over != [], do: Mix.shell().info("  " <> over_text(over))

    if parts != [],
      do: %{
        here: files ++ Enum.map(over, &elem(&1, 0)),
        parts: Enum.map(parts, &{&1.seat, &1.files})
      }
  end

  defp bin({seat, report}, cap, left) do
    cpus = report["cpus"] || Seat.cpus()
    load = max((report["load"] || 0) / max(cpus, 1), 1.0)
    %{seat: seat, room: left * cap * cpus / Seat.cpus() / load, most: left / load}
  end

  defp place(bins, over, file, ms) do
    case Enum.find_index(bins, &takes?(&1, file, ms)) do
      nil ->
        {bins, [{file, ms} | over]}

      index ->
        add =
          &%{&1 | files: [file | &1.files], ms: &1.ms + ms, bytes: &1.bytes + byte_size(file) + 1}

        {List.update_at(bins, index, add), over}
    end
  end

  defp takes?(bin, file, ms) do
    ms <= bin.most and bin.ms + ms <= bin.room and
      (bin.seat == :here or
         (bin.bytes + byte_size(file) < @names_bytes and file =~ @sendable))
  end

  defp said([], _files, _over, refused),
    do:
      "no seat of another host takes a part (#{refused}), so all of it runs here and a run " <>
        "stopped at the wall keeps the passes of the files it finished"

  defp said(parts, files, _over, _refused) do
    shares = for part <- parts, do: "#{length(part.files)} files on #{part.seat.name}"
    "cut into #{length(parts) + 1} parts: #{length(files)} files here, #{Enum.join(shares, ", ")}"
  end

  defp over_text(over) do
    {file, ms} = Enum.max_by(over, &elem(&1, 1))

    "#{length(over)} files of #{s(over |> Enum.map(&elem(&1, 1)) |> Enum.sum())} s fit no part " <>
      "and run here too, the longest #{file} at #{s(ms)} s"
  end

  # The seats of other hosts with room, each with its report, and why the others take none.
  defp seats(root, opts) do
    all = Keyword.get_lazy(opts, :seats, fn -> Remote.seats(root, parts: true) end)
    report = Keyword.get(opts, :report, &Remote.report/1)

    {seats, refused} =
      Enum.reduce(all, {[], []}, fn seat, {seats, refused} ->
        case report.(seat) do
          {:ok, report} ->
            if Route.room?(report, "precommit-step:" <> @step),
              do: {[{seat, report} | seats], refused},
              else: {seats, ["#{seat.name} has no room" | refused]}

          {:error, reason} ->
            {seats, ["#{seat.name} #{reason}" | refused]}
        end
      end)

    {Enum.reverse(seats),
     if(refused == [], do: "none is named", else: refused |> Enum.reverse() |> Enum.join(", "))}
  end

  @doc """
  Runs `cut`: `local` with the files of this host, each other part on its seat meanwhile.
  `local` runs once more with the files of a part its seat did not start. A red part raises
  with its output; a red local part stops the others.
  """
  @spec run(cut(), Path.t(), ([String.t()], :first | :refused -> term()), keyword()) :: term()
  def run(%{here: here, parts: parts}, root, local, opts \\ []) do
    submit = Keyword.get(opts, :submit, &submit(&1, &2, root))

    tasks =
      for {seat, files} <- parts, do: {Task.async(fn -> submit.(seat, files) end), seat, files}

    try do
      result = local.(here, :first)
      ended = for {task, seat, files} <- tasks, do: {seat, files, await(task, seat)}

      red =
        for {seat, _files, {{:ran, status, _seat}, out}} when status != 0 <- ended do
          Mix.shell().info(out)
          "#{seat.name} exit #{status}"
        end

      refused =
        for {seat, files, {{:unavailable, reasons}, _out}} <- ended do
          Mix.shell().info(
            "  #{seat.name} did not start its part (#{Enum.join(reasons, ", ")}); it runs here"
          )

          files
        end

      if refused != [], do: local.(Enum.concat(refused), :refused)
      if red != [], do: Mix.raise("test parts failed: " <> Enum.join(red, ", "))
      result
    after
      for {task, _seat, _files} <- tasks, do: Task.shutdown(task, :brutal_kill)
    end
  end

  defp await(task, seat) do
    case Task.yield(task, @beat_ms) do
      {:ok, answer} ->
        answer

      nil ->
        Mix.shell().info("  waiting for the part on #{seat.name}")
        await(task, seat)
    end
  end

  defp submit(seat, files, root) do
    {:ok, io} = StringIO.open("")
    Process.group_leader(self(), io)
    answer = Remote.submit([seat], root, "precommit-step:" <> @step, files: files, busy_s: 0)
    {_, out} = StringIO.contents(io)
    {answer, out}
  end

  defp s(ms), do: div(round(ms), 1000)
end
