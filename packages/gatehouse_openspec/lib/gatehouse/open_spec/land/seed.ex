defmodule Gatehouse.OpenSpec.Land.Seed do
  @moduledoc """
  Seeds a train's worktree from a warm build at the base's lock
  (`coding-loop/FR-951`).

  The store holds one prepared checkout per lock key under `<warm>/<key>/`,
  with its `deps/` and the `dev` and `test` envs of its `_build`, and a
  `COMPLETE` file written last. `prepare/4` picks the key of the base's
  `mix.lock`, builds that checkout when it is missing, copies its `deps/`
  and `_build` into the worktree and mends the links. It never copies from a
  build of another lock.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Handback
  alias Gatehouse.OpenSpec.LaneNew

  @complete "COMPLETE"
  @envs ~w(dev test)
  @wait_ms 2_000
  @unset ~w(MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS)

  @type prepared :: %{key: String.t(), seed: :hit | :refreshed, deps_get: boolean()}

  @doc """
  Seeds `worktree` for a train on `base` of the repository `root`. Options:
  `:warm` (the store, required), `:mix` (`fn dir, env, args -> {output,
  status}`), `:relocate` (`fn build, from, to -> any`).
  """
  @spec prepare(Path.t(), String.t(), Path.t(), keyword()) ::
          {:ok, prepared()} | {:error, String.t()}
  def prepare(root, base, worktree, opts) do
    warm = Keyword.fetch!(opts, :warm)

    with {:ok, lock} <- base_lock(root, base),
         key = key(lock),
         {:ok, seed} <- ensure(root, base, warm, key, opts) do
      copy(Path.join(warm, key), worktree, opts)

      with {:ok, deps_get} <- deps_get(worktree, lock, opts),
           do: {:ok, %{key: key, seed: seed, deps_get: deps_get}}
    end
  end

  @doc "The store key of the lock bytes `lock` under this Elixir and OTP."
  @spec key(binary()) :: String.t()
  def key(lock) do
    [String.trim(lock), 0, System.version(), 0, to_string(:erlang.system_info(:otp_release))]
    |> then(&:crypto.hash(:sha256, &1))
    |> Base.encode16(case: :lower)
  end

  defp base_lock(root, base) do
    case System.cmd("git", ["show", base <> ":mix.lock"], cd: root, stderr_to_stdout: true) do
      {lock, 0} -> {:ok, lock}
      {out, _} -> {:error, "no mix.lock at #{base} of #{root}: " <> String.trim(out)}
    end
  end

  defp ensure(root, base, warm, key, opts) do
    if complete?(warm, key) do
      {:ok, :hit}
    else
      File.mkdir_p!(warm)
      lock = Path.join(warm, key) <> ".lock"

      case take_lock(lock) do
        :ok ->
          try do
            if complete?(warm, key), do: {:ok, :hit}, else: refresh(root, base, warm, key, opts)
          after
            File.rm(lock)
          end

        :busy ->
          Process.sleep(Keyword.get(opts, :wait_ms, @wait_ms))
          ensure(root, base, warm, key, opts)
      end
    end
  end

  defp take_lock(path, retry? \\ true) do
    case File.open(path, [:write, :exclusive]) do
      {:ok, io} ->
        IO.write(io, System.pid())
        File.close(io)
        :ok

      {:error, :eexist} when retry? ->
        if holder_alive?(path), do: :busy, else: steal(path)

      _ ->
        :busy
    end
  end

  defp steal(path) do
    case File.rename(path, "#{path}.stale-#{System.unique_integer([:positive])}") do
      :ok -> take_lock(path, false)
      _ -> :busy
    end
  end

  defp holder_alive?(path) do
    case File.read(path) do
      {:ok, pid} when pid != "" ->
        pid = String.trim(pid)

        pid =~ ~r/^\d+$/ and
          match?({_, 0}, System.cmd("kill", ["-0", pid], stderr_to_stdout: true))

      _ ->
        true
    end
  end

  defp complete?(warm, key), do: File.regular?(Path.join([warm, key, @complete]))

  defp refresh(root, base, warm, key, opts) do
    dir = Path.join(warm, key)
    File.rm_rf!(dir)
    File.mkdir_p!(dir)

    with :ok <- export(root, base, dir),
         :ok <- run(dir, "dev", ["deps.get"], opts),
         :ok <- compile_envs(dir, opts) do
      File.write!(Path.join(dir, @complete), key <> "\n")
      {:ok, :refreshed}
    else
      {:error, _} = error ->
        File.rm_rf(dir)
        error
    end
  end

  defp export(root, base, dir) do
    tar = dir <> ".tar"

    with {_, 0} <-
           System.cmd("git", ["archive", "--format=tar", "-o", tar, base],
             cd: root,
             stderr_to_stdout: true
           ),
         {_, 0} <- System.cmd("tar", ["-xf", tar, "-C", dir], stderr_to_stdout: true) do
      File.rm(tar)
      :ok
    else
      {out, _} -> {:error, "could not export #{base} of #{root}: " <> String.trim(out)}
    end
  end

  defp compile_envs(dir, opts) do
    Enum.reduce_while(@envs, :ok, fn env, :ok ->
      case run(dir, env, ["compile"], opts) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp run(dir, env, args, opts) do
    case mix(opts).(dir, env, args) do
      {_, 0} ->
        :ok

      {out, status} ->
        {:error, "mix #{Enum.join(args, " ")} (#{env}) exited #{status}: " <> tail(out)}
    end
  end

  defp mix(opts), do: Keyword.get(opts, :mix, &run_mix/3)

  defp copy(seed, worktree, opts) do
    LaneNew.clone_in(seed, worktree)
    relocate = Keyword.get(opts, :relocate, &relocate/3)
    relocate.(Path.join(worktree, "_build"), seed, worktree)
    Handback.relink(Path.join(seed, "_build"), Path.join(worktree, "_build"))
    :ok
  end

  defp relocate(build, from, to) do
    module = Gatehouse.BuildCopy
    if Code.ensure_loaded?(module), do: apply(module, :main, [[build, from, to]])
    :ok
  end

  defp deps_get(worktree, lock, opts) do
    if File.read(Path.join(worktree, "mix.lock")) == {:ok, lock} do
      {:ok, false}
    else
      with :ok <- run(worktree, "dev", ["deps.get"], opts), do: {:ok, true}
    end
  end

  @doc """
  Runs `mix compile` of `env` in `worktree` as the step `name` and returns
  its compile seconds and the files compiled; a step that compiled no file
  spent no compile time. `:clock` is `fn -> milliseconds end`.
  """
  @spec step(atom(), Path.t(), String.t(), keyword()) ::
          {:ok, %{step: atom(), seconds: non_neg_integer(), files: non_neg_integer()}}
          | {:error, String.t()}
  def step(name, worktree, env, opts) do
    clock = Keyword.get(opts, :clock, fn -> System.monotonic_time(:millisecond) end)
    started = clock.()

    case mix(opts).(worktree, env, ["compile"]) do
      {out, 0} ->
        files = compiled_files(out)
        wall = div(clock.() - started + 500, 1000)
        {:ok, %{step: name, seconds: if(files > 0, do: wall, else: 0), files: files}}

      {out, status} ->
        {:error, "mix compile (#{env}) exited #{status}: " <> tail(out)}
    end
  end

  defp compiled_files(out) do
    ~r/^Compiling (\d+) files?/m
    |> Regex.scan(out)
    |> Enum.map(fn [_, n] -> String.to_integer(n) end)
    |> Enum.sum()
  end

  @doc "The train event line fields: the seed, `deps.get`, and each step's compile seconds and files."
  @spec event_fields(map(), [map()]) :: String.t()
  def event_fields(%{seed: seed, deps_get: deps_get}, steps) do
    ["seed=#{seed}", "deps_get=#{if deps_get, do: 1, else: 0}"]
    |> Enum.concat(
      Enum.flat_map(
        steps,
        &["#{&1.step}_compile_s=#{&1.seconds}", "#{&1.step}_files=#{&1.files}"]
      )
    )
    |> Enum.join(" ")
  end

  defp tail(out), do: out |> String.split("\n", trim: true) |> Enum.take(-10) |> Enum.join("\n")

  defp run_mix(dir, env, args) do
    System.cmd("mix", args,
      cd: dir,
      env: [{"MIX_ENV", env} | Enum.map(@unset, &{&1, nil})],
      stderr_to_stdout: true
    )
  end
end
