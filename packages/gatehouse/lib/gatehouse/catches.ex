defmodule Gatehouse.Catches do
  @failed_detail 500

  @moduledoc """
  The catch ledger: one row per step a gate ran, appended to
  `gatehouse/ledger.tsv` under the checkout's common git directory, which
  every worktree shares and nothing commits (`verification/FR-078`). A
  `warned` or `skipped` row ends with what it found or why it did not look
  (`testing/FR-923`), and a `failed` row with the first
  #{@failed_detail} characters of what the step said, so a failure reads
  from the ledger alone. A step reused on its input key is a `cached` row
  with 0 seconds and the key's first 12 characters (`testing/FR-1343`). Each
  step is also a `gate_step` event, one that ran with its `queued_ms`
  (`testing/FR-1386`), and the run a `gate_run` event (`Gatehouse.Events`,
  `verification/FR-1127`).
  """
  @moduledoc tier: :public

  alias Gatehouse.{Events, Result}

  @doc """
  The absolute path of the file `name` (default `ledger.tsv`) under the
  checkout's shared `gatehouse` directory, or nil outside git.
  """
  @spec path(Path.t(), String.t()) :: Path.t() | nil
  def path(root, name \\ "ledger.tsv") do
    case System.cmd("git", ~w(rev-parse --git-common-dir), cd: root, stderr_to_stdout: true) do
      {dir, 0} -> Path.join([Path.expand(String.trim(dir), root), "gatehouse", name])
      _ -> nil
    end
  end

  @doc """
  Appends a row and a `gate_step` event per result, one that did not run
  with 0 seconds (`testing/FR-1386`; an overload rerun, `testing/FR-1349`,
  ran), and one `gate_run` event; a failed write is printed and changes
  nothing. `env:` the environment the events' context is read from;
  `seconds:` the run's wall time, else the sum of its steps'; `toolchain:` the
  versions the run's `env` hash reads (`testing/FR-1387`), else this node's;
  `tree:` the working-tree hash the run's steps ran on, written on each
  `gate_step` event (`verification/FR-1184`), else one read here.
  """
  @spec record(Path.t(), String.t(), [Result.t()], keyword()) :: :ok
  def record(root, gate, results, opts \\ []) do
    at = DateTime.utc_now()
    write_rows(root, gate, results, at)
    write_events(root, gate, results, [at: at] ++ opts)
  end

  defp write_rows(root, gate, results, at) do
    with rows when rows != "" <- rows(root, gate, results, at),
         path when is_binary(path) <- path(root),
         :ok <- File.mkdir_p(Path.dirname(path)),
         :ok <- File.write(path, rows, [:append]) do
      :ok
    else
      skip when skip in ["", nil] ->
        :ok

      {:error, reason} ->
        Mix.shell().error("catch ledger not written: #{:file.format_error(reason)}")
    end

    :ok
  end

  defp write_events(root, gate, results, opts) do
    ran = Enum.filter(results, &ran?/1)
    seconds = Keyword.get_lazy(opts, :seconds, fn -> Enum.sum_by(ran, & &1.seconds) end)
    env = run_env(root, Keyword.get_lazy(opts, :toolchain, &toolchain/0))
    tree = Keyword.get_lazy(opts, :tree, fn -> tree(root) end)
    selected = opts[:selected]
    opts = [source: gate] ++ Keyword.take(opts, [:env, :at])
    steps = write_steps(root, gate, results, ran, tree, opts)

    failed =
      for %Result{status: status} = r <- results,
          status in [:failed, :blocked],
          do: Events.key(r.step.name)

    run =
      Events.append(
        root,
        "gate_run",
        %{
          "gate" => Events.key(gate),
          "status" => run_status(failed, results),
          "seconds" => Float.round(seconds / 1, 1),
          "steps" => length(results),
          "failed" => failed,
          "env" => env
        }
        |> then(&if(selected, do: Map.put(&1, "selected", selected), else: &1)),
        opts
      )

    case Enum.find([run | steps], &match?({:error, _}, &1)) do
      {:error, line} -> Mix.shell().error(line)
      nil -> :ok
    end

    :ok
  end

  @doc """
  Appends a `step_red` event for a step that failed, the moment it ends
  (`testing/FR-1238`): the gate, the step, the tree and the number of lines
  its message holds. Returns what `Gatehouse.Events.append/4` does.
  """
  @spec step_red(Path.t(), String.t() | atom(), Result.t(), keyword()) ::
          :ok | {:error, String.t()}
  def step_red(root, gate, %Result{} = result, opts \\ []) do
    gate = to_string(gate)
    lines = (result.message || "") |> String.split("\n", trim: true) |> length()

    data = %{
      "gate" => Events.key(gate),
      "step" => Events.key(result.step.name),
      "failures" => max(lines, 1),
      "seconds" => Float.round(result.seconds / 1, 1)
    }

    data = if tree = tree(root), do: Map.put(data, "tree", tree), else: data
    Events.append(root, "step_red", data, [source: gate] ++ opts)
  end

  @cheap_window 50
  @cheap_passes 5

  @doc """
  The step keys of `gate` measured as cheap (`testing/FR-1309`): among each
  step's last #{@cheap_window} `gate_step` events, at least #{@cheap_passes}
  passes whose median seconds is under `threshold`.
  """
  @spec cheap(Path.t(), String.t() | atom(), number()) :: MapSet.t(String.t())
  def cheap(root, gate, threshold) do
    cheap_from(Events.read(root, kind: "gate_step"), gate, threshold)
  end

  @doc false
  def cheap_from(events, gate, threshold) do
    gate = Events.key(to_string(gate))

    for %{"kind" => "gate_step", "data" => %{"gate" => ^gate, "step" => step} = data} <- events,
        data["status"] not in ["cached", "earlier"],
        reduce: %{} do
      acc -> Map.update(acc, step, [data], &[data | &1])
    end
    |> Enum.flat_map(fn {step, newest_first} ->
      passes =
        for %{"status" => status, "seconds" => seconds} <- Enum.take(newest_first, @cheap_window),
            status in ["ok", "warned"],
            is_number(seconds),
            do: seconds

      if length(passes) >= @cheap_passes and median(passes) < threshold, do: [step], else: []
    end)
    |> MapSet.new()
  end

  @doc false
  def priorities(events, gate) do
    key = Events.key(to_string(gate))

    events
    |> Enum.filter(&(&1["data"]["gate"] == key and &1["kind"] in ["gate_run", "gate_step"]))
    |> Enum.chunk_by(&{&1["at"], &1["sha"], &1["lane"]})
    |> Enum.flat_map(&graded_steps/1)
    |> Enum.take(-@cheap_window)
    |> List.flatten()
    |> Enum.group_by(& &1["step"])
    |> Enum.flat_map(fn {step, rows} ->
      counted = Enum.filter(rows, &(&1["status"] in ["ok", "warned", "failed"]))

      times =
        for row <- counted,
            row["status"] != "failed",
            is_number(row["seconds"]),
            do: row["seconds"]

      failures = Enum.count(counted, &(&1["status"] == "failed"))

      if length(counted) >= 20 and times != [] do
        [{step, failures / max(median(times), 0.1)}]
      else
        []
      end
    end)
    |> Map.new()
  end

  defp graded_steps(events) do
    case Enum.reverse(events) do
      [%{"kind" => "gate_run", "data" => %{"status" => status, "steps" => n}} | steps]
      when status in ["passed", "failed"] and length(steps) == n ->
        rows = Enum.map(steps, & &1["data"])

        complete =
          Enum.all?(steps, &(&1["kind"] == "gate_step")) and
            not Enum.any?(rows, &(&1["status"] == "environment"))

        if complete and (status == "passed" or Enum.any?(rows, &(&1["status"] == "failed"))),
          do: [rows],
          else: []

      _ ->
        []
    end
  end

  defp median(values) do
    sorted = Enum.sort(values)
    count = length(sorted)
    middle = div(count, 2)

    if rem(count, 2) == 1,
      do: Enum.at(sorted, middle),
      else: (Enum.at(sorted, middle - 1) + Enum.at(sorted, middle)) / 2
  end

  @doc """
  Each step's median seconds over its last `window` ledger rows that ran (a
  `cached` row ran nothing), whatever the gate (`testing/FR-1292`): `%{step
  => seconds}`, empty with no ledger.
  """
  @spec medians(Path.t(), pos_integer()) :: %{String.t() => number()}
  def medians(root, window \\ 20) do
    with path when is_binary(path) <- path(root),
         {:ok, text} <- File.read(path) do
      for line <- String.split(text, "\n", trim: true),
          [_time, _gate, step, status, seconds | _] <- [String.split(line, "\t")],
          status != "cached",
          {seconds, ""} <- [Float.parse(seconds)],
          reduce: %{} do
        acc -> Map.update(acc, step, [seconds], &[seconds | &1])
      end
      |> Map.new(fn {step, newest_first} -> {step, median(Enum.take(newest_first, window))} end)
    else
      _ -> %{}
    end
  end

  @locks ~w(mix.lock package-lock.json yarn.lock pnpm-lock.yaml)

  # testing/FR-1387: the versions, the tracked lock files' blobs and the
  # image digest a container run is given in `GATEHOUSE_IMAGE_DIGEST`.
  defp run_env(root, toolchain) do
    locks =
      case git(root, ["ls-files", "-s", "--" | Enum.map(@locks, &":(glob)**/#{&1}")]) do
        {listed, 0} -> listed
        _ -> ""
      end

    [Enum.sort(toolchain), locks, Gatehouse.Config.env("GATEHOUSE_IMAGE_DIGEST")]
    |> :erlang.term_to_binary()
    |> then(&:crypto.hash(:sha256, &1))
    |> Base.encode16(case: :lower)
    |> binary_part(0, 16)
  end

  defp toolchain do
    %{
      "elixir" => System.version(),
      "otp" => otp_version(),
      "node" => node_version()
    }
  end

  defp otp_version do
    release = System.otp_release()

    case File.read(Path.join([:code.root_dir(), "releases", release, "OTP_VERSION"])) do
      {:ok, version} -> String.trim(version)
      _ -> release
    end
  end

  defp node_version do
    with node when is_binary(node) <- System.find_executable("node"),
         {version, 0} <- System.cmd(node, ["--version"], stderr_to_stdout: true) do
      String.trim(version)
    else
      _ -> nil
    end
  rescue
    _ -> nil
  end

  defp run_status([_ | _], _results), do: "failed"

  defp run_status([], results),
    do: if(Enum.any?(results, &(&1.status == :environment)), do: "environment", else: "passed")

  defp ran?(%Result{status: status, kind: kind}),
    do: status not in [:earlier, :cached, :environment] or kind in [:overload, :load_red]

  defp write_steps(root, gate, results, ran, tree, opts) do
    flaked = flaked(root, gate, ran, tree)

    steps =
      for r <- results do
        r =
          if ran?(r),
            do: r,
            else: %{r | seconds: 0.0, stats: Map.delete(r.stats || %{}, "queued_ms")}

        Events.append(root, "gate_step", step_data(gate, r, tree), opts)
      end

    steps ++
      for step <- flaked do
        data = %{"gate" => Events.key(gate), "step" => step, "tree" => tree}
        Events.append(root, "step_flake", data, opts)
      end
  end

  defp step_data(gate, %Result{} = result, tree) do
    data = %{
      "gate" => Events.key(gate),
      "step" => Events.key(result.step.name),
      "status" => Atom.to_string(result.status),
      "seconds" => Float.round(result.seconds / 1, 1)
    }

    data = Map.merge(data, result.stats || %{})

    data = if tree, do: Map.put(data, "tree", tree), else: data

    if is_binary(result.message) and result.status in [:warned, :skipped, :failed],
      do: Map.put(data, "signature", Events.signature(result.message)),
      else: data
  end

  # The steps that passed now and failed in the previous run of `gate` on the same tree:
  # `step_flake`s (`testing/FR-1083`).
  # ⚠️ Only the lines naming the tree are decoded, so the event file's size costs a scan.
  defp flaked(_root, _gate, _ran, nil), do: []

  defp flaked(root, gate, ran, tree) do
    passed =
      for %Result{status: status} = r <- ran,
          status in [:ok, :warned],
          do: Events.key(r.step.name)

    last = if passed == [], do: %{}, else: previous(root, Events.key(gate), tree)
    for step <- passed, last[step] == "failed", do: step
  end

  defp previous(root, gate, tree) do
    with path when is_binary(path) <- Events.path(root),
         {:ok, text} <- File.read(path) do
      needle = ~s("tree":"#{tree}")

      for line <- String.split(text, "\n", trim: true),
          String.contains?(line, needle),
          {:ok, %{"kind" => "gate_step", "data" => %{"gate" => ^gate} = data}} <-
            [JSON.decode(line)],
          into: %{},
          do: {data["step"], data["status"]}
    else
      _ -> %{}
    end
  end

  defp tree(root) do
    with {head, 0} <- git(root, ~w(rev-parse -q --verify HEAD^{tree})),
         {diff, 0} <- git(root, ~w(diff HEAD --binary --no-ext-diff --no-color)) do
      :crypto.hash(:sha256, [head, diff]) |> Base.encode16(case: :lower) |> binary_part(0, 16)
    else
      _ -> nil
    end
  end

  defp git(root, args) do
    System.cmd("git", args, cd: root, stderr_to_stdout: true)
  rescue
    _ -> {"", 1}
  end

  defp rows(root, gate, results, at) do
    time = at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    head = head(root)

    for %Result{status: status} = result <- results,
        status not in [:earlier, :environment],
        into: "" do
      seconds = :erlang.float_to_binary(result.seconds / 1, decimals: 1)

      Enum.join([time, gate, result.step.name, status, seconds, head | detail(result)], "\t") <>
        "\n"
    end
  end

  defp detail(%Result{status: :cached, key: key}) when is_binary(key),
    do: [String.slice(key, 0, 12)]

  defp detail(%Result{status: status, message: message})
       when status in [:warned, :skipped] and is_binary(message),
       do: [flat(message)]

  defp detail(%Result{status: :failed, message: message} = result) when is_binary(message),
    do: [rerun(result) <> String.slice(flat(message), 0, @failed_detail)]

  # A step that ran twice on a timed-out `:application_controller` call says
  # so in its row, passed or failed (`gates/FR-033`).
  defp detail(%Result{status: :ok, stats: %{"rerun" => call}}), do: ["reran after #{call}"]
  defp detail(_result), do: []

  defp rerun(%Result{stats: %{"rerun" => call}}), do: "reran after #{call}: "
  defp rerun(_result), do: ""

  defp flat(message), do: String.replace(message, ~r/\s*[\n\t]\s*/, " ")

  defp head(root) do
    case System.cmd("git", ~w(rev-parse --short HEAD), cd: root, stderr_to_stdout: true) do
      {sha, 0} -> String.trim(sha)
      _ -> ""
    end
  end
end
