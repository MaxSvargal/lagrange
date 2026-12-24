defmodule Lagrange.Loop.FocusedTests do
  @moduledoc """
  A coder's focused test run, `mix lagrange.focus` (`coding-loop/FR-1660`).
  Each path names a `*_test.exs` file under a `test/` directory or one of the
  project's `test_paths`, relative to the checkout, with an optional `:LINE`. The precommit route
  (`Lagrange.Loop.Gate.Route`, kind `mix precommit`) decides where they run:
  a remote seat gets the worktree's tree as a bundle on its
  `lagrange-lane-gate REPO files:PATH,...` entry (`deployment/FR-1623`,
  `Lagrange.Loop.Gate.Bundle`), and a seat that refuses the run, or loses it
  twice after it started, leaves it to run here as an overflow, as the precommit
  route does (`coding-loop/FR-1891`). Here
  is one `mix test` per directory holding the files' `test/`, with the
  checkout's `deps/` when that directory has none.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Gate.{Bundle, Route}

  @kind "mix precommit"
  @started ~r/^lane-gate: seat \d+ of \S+ runs tree /m
  @lost 255
  @usage 2
  @path ~r{\A[A-Za-z0-9._/-]+(?::\d+)?\z}

  @type group :: {app_dir :: String.t(), args :: [String.t()], env :: [{String.t(), String.t()}]}

  @doc """
  Runs `paths` from the checkout `dir` and returns the exit status: 2 with a
  line on standard error for a path the entry would refuse. `:choose`
  (`(dir, kind -> {decision, line})`), `:send` (`(seat, dir, gate -> {out,
  status} | {:error, reason})`) and `:local` (`(dir, [group] -> status)`)
  replace the route, the seat's call and the local run.
  """
  @spec run(Path.t(), [String.t()], keyword()) :: non_neg_integer()
  def run(dir, paths, opts \\ []) do
    case gate(dir, paths) do
      {:error, reason} ->
        IO.puts(:stderr, "lagrange.focus: #{reason}")
        IO.puts(:stderr, "usage: mix lagrange.focus PATH[:LINE] [PATH[:LINE] ...]")
        @usage

      {:ok, relative} ->
        here = fn dir, groups -> local_or_seat(dir, groups, relative) end
        local = fn -> Keyword.get(opts, :local, here).(dir, groups(dir, relative)) end

        case choose(Keyword.get(opts, :choose, &Route.choose/2), dir) do
          {:local, line} ->
            if line, do: IO.puts(line)
            local.()

          {{:remote, seat}, line} ->
            IO.puts(line)
            gate = "files:" <> Enum.join(relative, ",")
            send = fn -> Keyword.get(opts, :send, &Bundle.send/3).(seat, dir, gate) end
            sent(again_if_lost(send.(), seat, send), seat, local)
        end
    end
  end

  defp choose(choose, dir) do
    choose.(dir, @kind)
  rescue
    error -> {:local, "route #{@kind}: #{Exception.message(error)} -> local"}
  end

  # coding-loop/FR-1891: a lost seat is asked once more before the run overflows here.
  defp again_if_lost({out, @lost} = sent, seat, send) do
    if Regex.match?(@started, out) do
      IO.puts(out)

      IO.puts(
        "route: #{seat.name} lost the connection after the run started; asking it once more"
      )

      send.()
    else
      sent
    end
  end

  defp again_if_lost(sent, _seat, _send), do: sent

  defp sent({:error, reason}, seat, local), do: here(seat, reason, local)

  defp sent({out, status}, seat, local) do
    cond do
      not Regex.match?(@started, out) ->
        here(seat, "refused the run (exit #{status}#{said(out)})", local)

      status == @lost ->
        IO.puts(out)
        here(seat, "lost the connection after the run started (exit #{@lost})", local)

      true ->
        IO.puts(out)
        status
    end
  end

  defp here(seat, reason, local) do
    IO.puts("route: #{seat.name} #{reason}; running here")
    local.()
  end

  defp said(out) do
    case out |> String.split("\n") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == "")) do
      [] -> ""
      lines -> ": " <> List.last(lines)
    end
  end

  @doc """
  `{:ok, paths}` relative to `dir`, or `{:error, reason}`: each a relative
  path of a `*_test.exs` file under a `test/` directory or `test_paths` (those
  of the running Mix project), with an optional `:LINE`, as the entry's
  `files:` gate takes it. An absolute path inside
  `dir` is made relative.
  """
  @spec gate(Path.t(), [String.t()], [String.t()]) :: {:ok, [String.t()]} | {:error, String.t()}
  def gate(dir, paths, test_paths \\ Mix.Project.config()[:test_paths] || [])
  def gate(_dir, [], _test_paths), do: {:error, "name at least one test file"}

  def gate(dir, paths, test_paths) do
    Enum.reduce_while(paths, {:ok, []}, fn path, {:ok, acc} ->
      relative = relative(dir, path)

      case refusal(relative, test_paths) do
        nil -> {:cont, {:ok, acc ++ [relative]}}
        why -> {:halt, {:error, "#{path} #{why}"}}
      end
    end)
  end

  defp relative(dir, "/" <> _ = path), do: Path.relative_to(path, Path.expand(dir))
  defp relative(_dir, path), do: path

  defp refusal(path, test_paths) do
    file = path |> String.split(":", parts: 2) |> hd()

    cond do
      not Regex.match?(@path, path) or String.starts_with?(path, "/") or
          String.contains?(path, "..") ->
        "is not a test file path inside the checkout"

      not String.ends_with?(file, "_test.exs") ->
        "is not a test file (*_test.exs)"

      not (String.contains?("/" <> file, "/test/") or
               String.starts_with?(file, Enum.map(test_paths, &(&1 <> "/")))) ->
        "is not under a test/ directory, nor in the test_paths of mix.exs"

      true ->
        nil
    end
  end

  @doc """
  The local runs of `paths`: one `{app_dir, args, env}` per directory that
  holds a file's first `test/`, in the files' order, each file relative to
  it, with `MIX_DEPS_PATH` at `dir`'s `deps/` when the directory has none.
  """
  @spec groups(Path.t(), [String.t()]) :: [group()]
  def groups(dir, paths) do
    paths
    |> Enum.group_by(&app_dir/1)
    |> Enum.sort_by(fn {app, _} -> Enum.find_index(paths, &(app_dir(&1) == app)) end)
    |> Enum.map(fn {app, files} ->
      args =
        if app == ".",
          do: files,
          else: Enum.map(files, &String.replace_prefix(&1, app <> "/", ""))

      {app, args, env(dir, app)}
    end)
  end

  defp app_dir("test/" <> _), do: "."

  defp app_dir(path) do
    case String.split(path, "/test/", parts: 2) do
      [app, _file] -> app
      [_path] -> "."
    end
  end

  defp env(dir, app) do
    deps = Path.join(Path.expand(dir), "deps")

    if app != "." and File.dir?(deps) and not File.dir?(Path.join([dir, app, "deps"])),
      do: [{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", deps}],
      else: [{"MIX_ENV", "test"}]
  end

  # coding-loop/FR-10458: with no container engine here a test needing the
  # database cannot run; a host with `lagrange-lane-run` sends the files to a seat.
  defp local_or_seat(dir, groups, relative) do
    with exe when is_binary(exe) <- find("lagrange-lane-run"),
         false <- docker?() do
      args = [repo(dir), "files:" <> Enum.join(relative, ","), "--wait", "1800"]
      IO.puts("route: no docker here; " <> Enum.join(["lagrange-lane-run" | args], " "))

      {_, code} =
        Lagrange.Loop.Spawn.cmd(exe, args,
          cd: dir,
          into: IO.stream(:stdio, :line),
          stderr_to_stdout: true,
          max_output: :infinity,
          deadline: 1_900_000
        )

      code
    else
      _ -> local(dir, groups)
    end
  end

  defp find(name) do
    case :os.find_executable(
           String.to_charlist(name),
           String.to_charlist(Lagrange.Env.get("PATH", ""))
         ) do
      false -> nil
      path -> to_string(path)
    end
  end

  defp docker? do
    with exe when is_binary(exe) <- find("docker"),
         {_, 0} <-
           Lagrange.Loop.Spawn.cmd(exe, ["info"], stderr_to_stdout: true, deadline: 10_000) do
      true
    else
      _ -> false
    end
  end

  defp repo(dir) do
    case Lagrange.Loop.Spawn.cmd("git", ["-C", dir, "remote", "get-url", "origin"],
           stderr_to_stdout: true,
           deadline: 30_000
         ) do
      {url, 0} -> url |> String.trim() |> Path.basename(".git")
      _ -> Path.basename(Path.expand(dir))
    end
  end

  defp local(dir, groups) do
    Enum.reduce(groups, 0, fn {app, args, env}, status ->
      {_, code} =
        Lagrange.Loop.Spawn.cmd("mix", ["test" | args],
          deadline: 3_600_000,
          cd: Path.join(dir, app),
          env: env,
          into: IO.stream(:stdio, :line),
          stderr_to_stdout: true
        )

      if code == 0, do: status, else: code
    end)
  end
end
