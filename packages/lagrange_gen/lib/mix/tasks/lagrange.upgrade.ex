defmodule Mix.Tasks.Lagrange.Upgrade do
  use Boundary, classify_to: LagrangeGen
  @example "mix lagrange.upgrade e10b9f07bbb3fdd79ca7b8d6e7ce94bba3c3f21b"
  @moduledoc """
  Moves the product's Lagrange pin to a ref in one command (`platform/FR-075`):
  rewrites the `ref:` of `{:lagrange, git: ...}` in `mix.exs`, runs
  `mix deps.update lagrange`, then `mix <package>.upgrade <old> <new> --yes`
  for each package the product uses that ships one keyed by ref at the new
  ref (not by version, as `lagrange_gen.upgrade` is), then
  `mix precommit`, and writes the commit message to
  `tmp/lagrange_upgrade_message.txt`: the new ref, `git log --oneline` between
  the refs over the product's packages and the CHANGELOG lines they added.
  It does not commit, and exits non-zero when a step fails.

  The framework checkout is `LAGRANGE_PATH` when set, else `deps/lagrange`.
  `--dry-run` writes nothing: it prints the pin's diff, the upgraders it would
  run and the message. `--json` prints the steps and their results as JSON.

  ```bash
  #{@example}
  ```
  """
  @shortdoc "Moves the product's Lagrange pin to a ref"

  use Mix.Task

  @message "tmp/lagrange_upgrade_message.txt"
  @child_env ~w(MIX_ENV MIX_TARGET MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE LAGRANGE_PATH)
  @pin ~r/(\{:lagrange,[^}]*?\bref:\s*")([^"]+)(")/s

  @impl Mix.Task
  def run(argv) do
    {opts, ref} =
      case OptionParser.parse(argv, strict: [dry_run: :boolean, json: :boolean]) do
        {opts, [ref], []} -> {opts, ref}
        _other -> Mix.raise("Usage: mix lagrange.upgrade <ref> [--dry-run] [--json]")
      end

    unless ref =~ ~r/^[\w.\/-]+$/, do: Mix.raise("Not a git ref: #{inspect(ref)}")

    mix_exs = File.read!("mix.exs")

    old =
      case Regex.run(@pin, mix_exs) do
        [_pin, _head, old, _tail] -> old
        nil -> Mix.raise(~s|mix.exs pins no {:lagrange, git: ..., ref: "..."}|)
      end

    unless commit?(ref), do: git(["fetch", "--quiet", "origin"])
    unless commit?(ref), do: Mix.raise("The framework checkout has no ref #{ref}")

    steps = if opts[:dry_run], do: plan(old, ref), else: upgrade(mix_exs, old, ref, opts[:json])
    report(steps, opts[:json])
    if Enum.any?(steps, &(&1.result == "failed")), do: exit({:shutdown, 1})
  end

  defp upgrade(mix_exs, old, new, quiet?) do
    File.write!("mix.exs", Regex.replace(@pin, mix_exs, "\\g{1}#{new}\\g{3}", global: false))
    pin = %{step: "pin", from: old, to: new, result: "ok"}
    deps = step("deps.update", ["deps.update", "lagrange"], quiet?)

    upgraders =
      for package <- upgraders(new),
          do: step("#{package}.upgrade", ["#{package}.upgrade", old, new, "--yes"], quiet?)

    precommit = step("precommit", ["precommit"], quiet?)
    message = message(old, new)
    File.mkdir_p!(Path.dirname(@message))
    File.write!(@message, message)

    [pin, deps | upgraders] ++
      [precommit, %{step: "message", path: @message, result: "ok", message: message}]
  end

  defp plan(old, new) do
    [
      %{
        step: "pin",
        from: old,
        to: new,
        result: "planned",
        diff: ~s|- ref: "#{old}"\n+ ref: "#{new}"|
      }
    ] ++
      for(package <- upgraders(new), do: %{step: "#{package}.upgrade", result: "planned"}) ++
      [%{step: "message", path: @message, result: "planned", message: message(old, new)}]
  end

  defp step(name, args, quiet?) do
    case Mix.shell().cmd(Enum.join(["mix" | args], " "), quiet: quiet? == true, env: child_env()) do
      0 -> %{step: name, result: "ok"}
      status -> %{step: name, result: "failed", exit: status}
    end
  end

  defp child_env, do: for(name <- @child_env, do: {name, LagrangeApp.Env.get(name)})

  defp report(steps, true), do: Mix.shell().info(JSON.encode!(%{steps: steps}))

  defp report(steps, _text) do
    for step <- steps do
      if step[:diff], do: Mix.shell().info("mix.exs\n" <> step.diff)

      Mix.shell().info(
        "#{step.step}: #{step.result}" <> if(step[:exit], do: " (exit #{step.exit})", else: "")
      )
    end

    %{message: message, path: path} = List.last(steps)
    Mix.shell().info("\nCommit message (#{path}):\n\n" <> message)
  end

  defp upgraders(ref) do
    for package <- packages(ref),
        {:ok, source} <- [
          git(["show", "#{ref}:packages/#{package}/lib/mix/tasks/#{package}.upgrade.ex"])
        ],
        not String.contains?(source, "Igniter.Upgrades"),
        do: package
  end

  defp packages(ref) do
    umbrella = for {_app, path} <- Mix.Project.apps_paths() || %{}, do: Path.join(path, "mix.exs")

    named =
      for path <- ["mix.exs" | umbrella],
          name <- names(File.read!(path)),
          do: name

    closure(Enum.uniq(named), ref, MapSet.new())
  end

  defp closure([], _ref, seen), do: Enum.sort(seen)

  defp closure([package | rest], ref, seen) do
    if MapSet.member?(seen, package) do
      closure(rest, ref, seen)
    else
      case git(["show", "#{ref}:packages/#{package}/mix.exs"]) do
        {:ok, source} -> closure(names(source) ++ rest, ref, MapSet.put(seen, package))
        :error -> closure(rest, ref, seen)
      end
    end
  end

  defp names(source), do: ~r/\blagrange_[a-z0-9_]+\b/ |> Regex.scan(source) |> List.flatten()

  defp message(old, new) do
    paths = Enum.map(packages(new), &"packages/#{&1}")
    {:ok, log} = git(["log", "--oneline", "#{old}..#{new}", "--" | paths])

    changes =
      for path <- paths,
          {:ok, diff} = git(["diff", old, new, "--", path <> "/CHANGELOG.md"]),
          lines =
            for(
              "+" <> line <- String.split(diff, "\n"),
              not String.starts_with?(line, "++"),
              do: line
            ),
          Enum.any?(lines, &(String.trim(&1) != "")),
          do: "#{Path.basename(path)}:\n" <> Enum.join(lines, "\n")

    Enum.join(
      [
        "Move the Lagrange pin to #{new}",
        "#{old}..#{new}:\n" <> String.trim_trailing(log) | changes
      ],
      "\n\n"
    ) <>
      "\n"
  end

  defp commit?(ref), do: match?({:ok, _}, git(["cat-file", "-e", "#{ref}^{commit}"]))

  defp git(args) do
    case System.cmd("git", ["-C", LagrangeApp.Env.get("LAGRANGE_PATH") || "deps/lagrange" | args],
           stderr_to_stdout: true
         ) do
      {out, 0} -> {:ok, out}
      {_out, _status} -> :error
    end
  end
end
