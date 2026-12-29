defmodule Gatehouse.Person.Runbook do
  @moduledoc """
  A person's steps as a file, run in order up to the first failure
  (`coding-loop/FR-472`). One step per line, `kind arguments`, the arguments
  split as a shell splits words but never run by a shell; a blank line or
  one starting with `#` is skipped, and a first line `in DIR` runs the steps
  in DIR (relative to the runbook).

      check CMD [ARG...]          runs CMD; its exit is the step's
      commit SUBJECT [--body TEXT]... [--trailer "Key: value"]... [--path P]...
      merge ARG...                git merge --no-edit ARG...
      push ARG...                 git push ARG...
      prepush [ARG...]            mix prepush ARG...
      approve ARG...              mix gatehouse.openspec.approve ARG... --commit
      instruct ARG...             mix gatehouse.instruct ARG...

  A `commit` builds its message so every trailer sits in the last paragraph
  (design D2). The run keeps the actor that started it: an `agent` may not
  push, and neither an `agent` nor a `runner` may commit an `Approved-By`
  trailer, `approve` or `instruct`, as elsewhere approval and pushing are a
  person's.

  A step whose result the tree already holds is `skipped` and counts as
  passed (`coding-loop/FR-2163`): a merged branch, a commit with nothing to
  commit, an approved change, a recorded instruction. A second run so goes
  on where the first stopped. `dry_run: true` runs every step but `push` on
  a throwaway clone of the directory (`Gatehouse.Clone.with_checkout/2`)
  and writes no log; a `check` that names a path or a host outside the
  directory still reaches it.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Actor, Clone, Config, Instruct}

  @kinds ~w(check commit merge push prepush approve instruct)

  @type step :: %{n: pos_integer(), kind: String.t(), args: [String.t()], line: String.t()}
  @type t :: %{dir: Path.t(), steps: [step()]}
  @type result ::
          {:ok, non_neg_integer()}
          | {:stopped, pos_integer(), non_neg_integer(), String.t(), integer()}

  @doc "The runbook at `path`, or the reason it cannot run."
  @spec read(Path.t()) :: {:ok, t()} | {:error, String.t()}
  def read(path) do
    with {:ok, text} <- read_file(path) do
      parse(text, Path.dirname(Path.expand(path)))
    end
  end

  defp read_file(path) do
    case File.read(path) do
      {:ok, text} -> {:ok, text}
      {:error, reason} -> {:error, "#{path}: #{:file.format_error(reason)}"}
    end
  end

  @doc "The runbook of `text`, its relative `in DIR` taken from `base`."
  @spec parse(String.t(), Path.t()) :: {:ok, t()} | {:error, String.t()}
  def parse(text, base) do
    lines =
      text
      |> String.split("\n")
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == "" or String.starts_with?(&1, "#")))

    {dir, lines} =
      case lines do
        ["in " <> dir | rest] -> {Path.expand(String.trim(dir), base), rest}
        _ -> {File.cwd!(), lines}
      end

    lines
    |> Enum.with_index(1)
    |> Enum.reduce_while({:ok, []}, fn {line, n}, {:ok, acc} ->
      case step(line, n) do
        {:ok, step} -> {:cont, {:ok, [step | acc]}}
        {:error, reason} -> {:halt, {:error, "line #{n} (#{line}): #{reason}"}}
      end
    end)
    |> case do
      {:ok, []} -> {:error, "no steps"}
      {:ok, steps} -> {:ok, %{dir: dir, steps: Enum.reverse(steps)}}
      error -> error
    end
  end

  defp step(line, n) do
    case split(line) do
      {:ok, [kind | args]} when kind in @kinds ->
        shape(%{n: n, kind: kind, args: args, line: line})

      {:ok, ["in" | _]} ->
        {:error, "`in DIR` is only the first line"}

      {:ok, [kind | _]} ->
        {:error, "#{kind} is not one of #{Enum.join(@kinds, ", ")}"}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp split(line) do
    {:ok, OptionParser.split(line)}
  rescue
    _ -> {:error, "unbalanced quotes"}
  end

  defp shape(%{kind: "check", args: []}), do: {:error, "check names no command"}

  defp shape(%{kind: kind, args: []}) when kind in ~w(merge push approve instruct),
    do: {:error, "#{kind} takes arguments"}

  defp shape(%{kind: "commit", args: args} = step) do
    case commit_message(args) do
      {:ok, _message, _paths} -> {:ok, step}
      error -> error
    end
  end

  defp shape(step), do: {:ok, step}

  @doc """
  Runs the runbook at `path`. `report` gets one line per step, `step N KIND
  exit E Ss` (also appended to `:log`, default `PATH.log`), then the summary.
  Options: `:into` takes the steps' output (stdout), `:actor` the actor
  (`Gatehouse.Actor.current/0`), `:env` more child variables, `:dry_run`
  rehearses on a clone.
  """
  @spec run(Path.t(), (String.t() -> any()), keyword()) :: result() | {:error, String.t()}
  def run(path, report, opts \\ []) do
    with {:ok, book} <- read(path),
         do: run_book(book, path, report, Keyword.put_new(opts, :log, path <> ".log"))
  end

  @doc "Runs `book` as `run/3` runs a file, `name` in its summary and `:log` required."
  @spec run_book(t(), String.t(), (String.t() -> any()), keyword()) ::
          result() | {:error, String.t()}
  def run_book(book, path, report, opts) do
    actor = Keyword.get_lazy(opts, :actor, &Actor.current/0)

    with :ok <- directory(book.dir),
         :ok <- permitted(book.steps, actor) do
      if opts[:dry_run] do
        Clone.with_checkout(book.dir, &steps(%{book | dir: &1}, path, report, opts))
      else
        log = Keyword.fetch!(opts, :log)
        File.mkdir_p!(Path.dirname(log))
        File.write!(log, "")

        say = fn line ->
          File.write!(log, line <> "\n", [:append])
          report.(line)
        end

        steps(book, path, say, opts)
      end
    end
  end

  defp steps(book, path, say, opts) do
    total = length(book.steps)

    result =
      Enum.reduce_while(book.steps, {:ok, 0}, fn step, {:ok, done} ->
        started = System.monotonic_time(:millisecond)
        status = settle(step, book.dir, opts)
        seconds = (System.monotonic_time(:millisecond) - started) / 1000

        if is_binary(status) do
          say.("step #{step.n} #{step.kind} #{status}")
          {:cont, {:ok, done + 1}}
        else
          say.(
            "step #{step.n} #{step.kind} exit #{status} #{:erlang.float_to_binary(seconds, decimals: 1)}s"
          )

          if status == 0,
            do: {:cont, {:ok, done + 1}},
            else: {:halt, {:stopped, step.n, done, step.kind, status}}
        end
      end)

    case result do
      {:ok, n} ->
        say.("ok #{n}/#{total}: #{path}")

      {:stopped, n, done, kind, status} ->
        say.("stopped at step #{n} (#{kind}, exit #{status}), #{done}/#{total} passed: #{path}")
    end

    result
  end

  # The exit of a step that ran, or the words for one that did not.
  defp settle(step, dir, opts) do
    cond do
      step.kind == "push" and opts[:dry_run] -> "not run: a dry run pushes nothing"
      done?(step, dir) -> "skipped"
      true -> exec(step, dir, opts)
    end
  end

  defp done?(%{kind: "merge", args: args}, dir) do
    refs = Enum.reject(args, &String.starts_with?(&1, "-"))

    refs != [] and
      Enum.all?(refs, &match?({_, 0}, git(dir, ["merge-base", "--is-ancestor", &1, "HEAD"])))
  end

  defp done?(%{kind: "commit", args: args}, dir) do
    {:ok, _message, paths} = commit_message(args)
    not match?({_, 0}, git(dir, ~w(rev-parse -q --verify MERGE_HEAD))) and clean?(dir, paths)
  end

  defp done?(%{kind: "approve", args: args}, dir),
    do: changes(args) != [] and unapproved(args, dir) == []

  defp done?(%{kind: "instruct", args: args}, dir),
    do: clean?(dir, []) and Instruct.recorded?(dir, Instruct.options(args))

  defp done?(_step, _dir), do: false

  defp clean?(dir, []), do: match?({_, 0}, git(dir, ~w(diff --cached --quiet)))
  defp clean?(dir, paths), do: match?({"", 0}, git(dir, ["status", "--porcelain", "--" | paths]))

  defp changes(args) do
    {_opts, changes, _} = OptionParser.parse(args, strict: [by: :string])
    changes
  end

  defp unapproved(args, dir) do
    proposed = Config.section(:openspec, dir)[:proposed_contract]

    Enum.reject(changes(args), fn change ->
      at = Path.join("openspec/changes", change)
      file = &File.read(Path.join([dir, at, &1]))

      with {:ok, yaml} <- file.(".openspec.yaml"),
           [_, status] when status not in ~w(draft proposed) <-
             Regex.run(~r/^status:\s*(\S+)/m, yaml) do
        clean?(dir, [at]) and
          (is_nil(proposed) or file.(proposed) in [{:error, :enoent}, file.("contract.yaml")])
      else
        _ -> false
      end
    end)
  end

  defp git(dir, args) do
    env = Config.child_env()
    System.cmd("git", args, cd: dir, env: env, stderr_to_stdout: true)
  end

  defp directory(dir) do
    if File.dir?(dir), do: :ok, else: {:error, "in #{dir}: no such directory"}
  end

  defp permitted(steps, actor) do
    Enum.find_value(steps, :ok, fn step ->
      cond do
        actor == :agent and step.kind == "push" ->
          {:error, "step #{step.n}: an agent may not #{step.kind}; a person runs this runbook"}

        actor in [:agent, :runner] and step.kind in ~w(approve instruct) ->
          {:error, "step #{step.n}: #{step.kind} is a person's, not the #{actor}'s"}

        actor in [:agent, :runner] and step.kind == "commit" and approves?(step.args) ->
          {:error, "step #{step.n}: an Approved-By trailer is a person's, not the #{actor}'s"}

        true ->
          nil
      end
    end)
  end

  defp approves?(args) do
    {:ok, message, _} = commit_message(args)
    message =~ ~r/^Approved-By:/mi
  end

  defp exec(%{kind: "check", args: [cmd | args]}, dir, opts), do: cmd(cmd, args, dir, opts)

  defp exec(%{kind: "merge", args: args}, dir, opts),
    do: cmd("git", ["merge", "--no-edit" | args], dir, opts)

  defp exec(%{kind: "push", args: args}, dir, opts), do: cmd("git", ["push" | args], dir, opts)

  defp exec(%{kind: "prepush", args: args}, dir, opts),
    do: cmd("mix", ["prepush" | args], dir, opts)

  # Without the changes an earlier run approved: approving one again is refused.
  defp exec(%{kind: "approve", args: args}, dir, opts) do
    args = args -- (changes(args) -- unapproved(args, dir))
    cmd("mix", ["gatehouse.openspec.approve" | args] ++ ["--commit"], dir, opts)
  end

  defp exec(%{kind: "instruct", args: args}, dir, opts),
    do: cmd("mix", ["gatehouse.instruct" | args], dir, opts)

  defp exec(%{kind: "commit", args: args}, dir, opts) do
    {:ok, message, paths} = commit_message(args)

    Gatehouse.TempPath.with_path("gatehouse-person", ".msg", fn file ->
      File.write!(file, message)

      paths = if paths == [], do: [], else: ["--" | paths]
      cmd("git", ["commit", "-F", file | paths], dir, opts)
    end)
  end

  @doc false
  @spec commit_message([String.t()]) :: {:ok, String.t(), [String.t()]} | {:error, String.t()}
  def commit_message(args) do
    case OptionParser.parse(args, strict: [body: :keep, trailer: :keep, path: :keep]) do
      {opts, [_ | _] = subject, []} ->
        trailers = Keyword.get_values(opts, :trailer)

        case Enum.reject(trailers, &(&1 =~ ~r/^[A-Za-z][A-Za-z0-9-]*: \S/)) do
          [] ->
            paragraphs =
              [Enum.join(subject, " ") | Keyword.get_values(opts, :body)] ++
                if(trailers == [], do: [], else: [Enum.join(trailers, "\n")])

            {:ok, Enum.join(paragraphs, "\n\n") <> "\n", Keyword.get_values(opts, :path)}

          bad ->
            {:error, "a trailer is `Key: value`, not #{inspect(hd(bad))}"}
        end

      {_, [], []} ->
        {:error, "commit names no subject"}

      {_, _, [{flag, _} | _]} ->
        {:error, "commit does not take #{flag}"}
    end
  end

  # The step runs one command, its program found on the PATH the run gives
  # its children, with GATEHOUSE_ACTOR kept as the run's.
  defp cmd(name, args, dir, opts) do
    env = Config.child_env() ++ Keyword.get(opts, :env, [])

    case executable(name, env, dir) do
      nil ->
        IO.puts(:stderr, "#{name}: not found")
        127

      exe ->
        {_, status} =
          System.cmd(exe, args,
            cd: dir,
            env: env,
            stderr_to_stdout: true,
            into: Keyword.get_lazy(opts, :into, fn -> IO.stream(:stdio, :line) end)
          )

        status
    end
  end

  defp executable(name, env, dir) do
    path =
      case List.keyfind(env, "PATH", 0) do
        {_, value} when is_binary(value) -> value
        _ -> System.get_env("PATH") || ""
      end

    cond do
      String.contains?(name, "/") ->
        file = Path.expand(name, dir)
        if File.regular?(file), do: file

      true ->
        path
        |> String.split(":", trim: true)
        |> Enum.map(&Path.join(&1, name))
        |> Enum.find(&(File.regular?(&1) and executable?(&1)))
    end
  end

  defp executable?(file) do
    case File.stat(file) do
      {:ok, %{mode: mode}} -> Bitwise.band(mode, 0o111) != 0
      _ -> false
    end
  end
end
