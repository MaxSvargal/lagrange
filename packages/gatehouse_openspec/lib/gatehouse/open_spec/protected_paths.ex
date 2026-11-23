defmodule Gatehouse.OpenSpec.ProtectedPaths do
  @moduledoc """
  The plugin's protected-path guard for Bash (`verification/FR-1209`). It
  splits a command into shell words with `Gatehouse.OpenSpec.ProtectedPaths.Words`,
  finds each write target of a redirection or of a writing command
  (`tee`, `cp`, `mv`, `rm`, `install`, `ln`, `touch`, `truncate`, `mkdir`,
  `rmdir`, `dd of=` and `sed -i`), resolves it against the working directory
  and compares it with the `readonly:` globs of `.gatehouse.exs`.

  No part of a command is compiled into a pattern. A target holding a
  variable, a command substitution, a glob or a `~` is judged by its literal
  text: denied when the text names a read-only path, else allowed. A command
  that cannot be split is judged the same way as a whole. A write by a
  program the command starts is left to the commit-time `readonly` step.
  A refused write to a registered store names the command its row gives
  (`coding-loop/FR-712`).
  """

  alias Gatehouse.OpenSpec.ProtectedPaths.{Words, Writers}

  @wrappers ~w(sudo command env exec nohup time builtin)
  @shells ~w(sh bash zsh dash)
  @depth 3

  @type verdict :: :allow | {:deny, String.t(), String.t()}

  @doc """
  The hook's answer for the PreToolUse JSON `input`: `{0, ""}` to allow, or
  `{2, message}` to deny. Anything it cannot read is allowed; it never raises.
  """
  @spec hook(String.t()) :: {0 | 2, String.t()}
  def hook(input) do
    with {:ok, %{"tool_input" => %{"command" => command}} = data} when is_binary(command) <-
           safe_decode(input),
         cwd when is_binary(cwd) <- cwd(data),
         root when is_binary(root) <- find_root(cwd),
         globs when globs != [] <- globs(root) do
      case judge(command, cwd, root, globs) do
        :allow -> {0, ""}
        {:deny, target, glob} -> {2, message(target, glob, writer(root, glob))}
      end
    else
      _ -> {0, ""}
    end
  rescue
    _ -> {0, ""}
  catch
    _, _ -> {0, ""}
  end

  # The verdict on `command` run in `cwd`, in a repository at `root` whose
  # read-only globs are `globs`; the tests call it with inputs `hook/1` cannot carry.
  @doc false
  @spec judge(String.t(), Path.t(), Path.t(), [String.t()]) :: verdict()
  def judge(command, cwd, root, globs) do
    do_judge(command, cwd, root, globs, @depth)
  rescue
    _ -> literal(command, globs)
  end

  defp do_judge(command, cwd, root, globs, depth) do
    case Words.tokens(command) do
      {:ok, tokens} -> walk(tokens, cwd, root, globs, depth)
      :error -> literal(command, globs)
    end
  end

  defp message(target, glob, writer) when is_binary(writer) do
    "#{target} is a store under the read-only path #{inspect(glob)} of .gatehouse.exs; " <>
      "an agent writes it only through `#{writer}`."
  end

  defp message(target, glob, nil) do
    "#{target} is under the read-only path #{inspect(glob)} of .gatehouse.exs, which an agent does not write. " <>
      "When the change needs it, write a Spec Change Request or ask a person."
  end

  # The writer of the store registered at `glob` (`coding-loop/FR-712`).
  defp writer(root, glob) do
    case Gatehouse.Store.rows(root) do
      {:ok, rows} -> Enum.find_value(rows, &(Gatehouse.Glob.match?(glob, &1.path) && &1.writer))
      _ -> nil
    end
  rescue
    _ -> nil
  end

  defp safe_decode(input) do
    JSON.decode(input)
  rescue
    _ -> :error
  catch
    _, _ -> :error
  end

  defp cwd(%{"cwd" => cwd}) when is_binary(cwd) and cwd != "", do: cwd
  defp cwd(_), do: File.cwd!()

  defp find_root(dir) do
    cond do
      File.regular?(Path.join(dir, ".gatehouse.exs")) -> dir
      dir == "/" or dir == "." -> nil
      true -> find_root(Path.dirname(dir))
    end
  end

  defp globs(root) do
    List.wrap(Gatehouse.Config.get(:readonly, [], root)) |> Enum.filter(&is_binary/1)
  end

  # --- the walk over tokens --------------------------------------------

  # Segments are runs of words between control operators; `(` and `)` save
  # and restore the working directory.
  defp walk(tokens, cwd, root, globs, depth) do
    {segments, _} = segments(tokens)

    segments
    |> Enum.reduce_while({cwd, []}, fn
      :push, {cur, stack} ->
        {:cont, {cur, [cur | stack]}}

      :pop, {cur, [prev | stack]} ->
        _ = cur
        {:cont, {prev, stack}}

      :pop, acc ->
        {:cont, acc}

      {:seg, items}, {cur, stack} ->
        {targets, next} = analyse(items, cur, root, globs, depth)

        case Enum.find_value(targets, &check(&1, root, globs)) do
          nil ->
            case nested(items, cur, root, globs, depth) do
              :allow -> {:cont, {next, stack}}
              denied -> {:halt, denied}
            end

          denied ->
            {:halt, denied}
        end
    end)
    |> case do
      {:deny, _, _} = denied -> denied
      _ -> :allow
    end
  end

  defp segments(tokens) do
    {segs, current} =
      Enum.reduce(tokens, {[], []}, fn
        {:op, op}, {segs, cur} when op in [:push, :pop] ->
          {[op | flush(segs, cur)], []}

        {:op, :sep}, {segs, cur} ->
          {flush(segs, cur), []}

        token, {segs, cur} ->
          {segs, [token | cur]}
      end)

    {Enum.reverse(flush(segs, current)), nil}
  end

  defp flush(segs, []), do: segs
  defp flush(segs, cur), do: [{:seg, Enum.reverse(cur)} | segs]

  # Splits a segment into words and redirection targets.
  defp split(items) do
    {words, redirs, _} =
      Enum.reduce(items, {[], [], nil}, fn
        {:redir, kind}, {w, r, _} -> {w, r, kind}
        {:word, text, exp}, {w, r, :target} -> {w, [{text, exp} | r], nil}
        {:word, _text, _exp}, {w, r, :skip} -> {w, r, nil}
        {:word, text, exp}, {w, r, nil} -> {[{text, exp} | w], r, nil}
        _, acc -> acc
      end)

    {Enum.reverse(words), Enum.reverse(redirs)}
  end

  # The write targets of one segment as `{text, expandable, kind}` and the
  # working directory after it.
  defp analyse(items, cwd, _root, _globs, _depth) do
    {words, redirs} = split(items)
    redir_targets = for {t, e} <- redirs, do: {t, e, :write}
    words = drop_assignments(words)

    case command(words, cwd) do
      {"cd", args, cwd2} ->
        {at(redir_targets, cwd), cd(args, cwd2)}

      {name, args, cwd2} ->
        {at(redir_targets, cwd) ++ at(Writers.targets(name, args), cwd2), cwd}

      nil ->
        {at(redir_targets, cwd), cwd}
    end
  end

  defp at(targets, cwd), do: for({text, exp, kind} <- targets, do: {text, exp, kind, cwd})

  defp drop_assignments(words) do
    Enum.drop_while(words, fn {text, exp} -> not exp and assignment?(text) end)
  end

  defp assignment?(text) do
    case String.split(text, "=", parts: 2) do
      [name, _] -> name != "" and Regex.match?(~r/\A[A-Za-z_][A-Za-z0-9_]*\z/, name)
      _ -> false
    end
  end

  # Returns the command name, its argument words and the cwd it runs in.
  defp command([], _cwd), do: nil

  defp command([{first, _} | rest] = words, cwd) do
    name = Path.basename(first)

    cond do
      name in @wrappers -> command(drop_assignments(skip_flags(rest)), cwd)
      name == "git" -> git(rest, cwd)
      true -> {name, tl(words), cwd}
    end
  end

  defp skip_flags(words), do: Enum.drop_while(words, fn {t, _} -> String.starts_with?(t, "-") end)

  defp git(words, cwd), do: git(words, cwd, cwd)

  defp git([{"-C", _}, {dir, exp} | rest], cwd, run_in) do
    git(rest, cwd, if(exp, do: :unknown, else: resolve_dir(dir, run_in)))
  end

  defp git([{"-c", _}, _ | rest], cwd, run_in), do: git(rest, cwd, run_in)

  defp git([{sub, _} | args], _cwd, run_in) when sub in ["rm", "mv"],
    do: {sub, args, run_in}

  defp git(_, _, _), do: nil

  defp resolve_dir(_dir, :unknown), do: :unknown
  defp resolve_dir(dir, cwd), do: Path.expand(dir, cwd)

  defp cd([{dir, false} | _], cwd) when cwd != :unknown and dir not in ["-", ""],
    do: resolve_dir(dir, cwd)

  defp cd([], cwd), do: cwd
  defp cd(_, _), do: :unknown

  # `sh -c 'code'` and `eval code` are judged as commands themselves.
  defp nested(_items, _cwd, _root, _globs, 0), do: :allow

  defp nested(items, cwd, root, globs, depth) do
    {words, _} = split(items)

    case command(drop_assignments(words), cwd) do
      {name, args, run_in} when name in @shells ->
        case Enum.drop_while(args, fn {t, _} -> t != "-c" end) do
          [_, {code, _} | _] -> do_judge(code, run_in, root, globs, depth - 1)
          _ -> :allow
        end

      {"eval", args, run_in} ->
        do_judge(Enum.map_join(args, " ", &elem(&1, 0)), run_in, root, globs, depth - 1)

      _ ->
        :allow
    end
  end

  # --- judging a target --------------------------------------------------

  defp check({text, expandable, kind, cwd}, root, globs) do
    cond do
      text == "" -> nil
      expandable -> deny_literal(text, globs)
      cwd == :unknown and Path.type(text) != :absolute -> deny_literal(text, globs)
      true -> deny_resolved(Path.expand(text, cwd), kind, root, globs, text)
    end
  end

  defp deny_resolved(abs, kind, root, globs, text) do
    case relative(abs, root) do
      nil ->
        nil

      rel ->
        Enum.find_value(globs, fn glob ->
          if hit?(glob, rel, kind) and not draft_contract?(root, rel, kind),
            do: {:deny, text, glob}
        end)
    end
  end

  # A write to a draft's `contract.yaml` passes (`verification/FR-1342`);
  # the status is judged by the working tree and `HEAD`.
  defp draft_contract?(root, rel, :write),
    do: Gatehouse.Readonly.draft_contract?(root, "HEAD", rel)

  defp draft_contract?(_root, _rel, _kind), do: false

  defp relative(abs, root) do
    root = Path.expand(root)

    cond do
      abs == root -> ""
      String.starts_with?(abs, root <> "/") -> String.replace_prefix(abs, root <> "/", "")
      true -> nil
    end
  end

  defp hit?(glob, rel, kind) do
    Gatehouse.Glob.match?(glob, rel) or Gatehouse.Glob.match?(glob, rel <> "/") or
      (kind == :tree and holds?(glob, rel))
  end

  # A removed or moved directory that holds read-only paths.
  defp holds?(glob, rel) do
    prefix = prefix(glob)
    rel == "" or String.starts_with?(prefix, rel <> "/")
  end

  defp deny_literal(text, globs) do
    Enum.find_value(globs, fn glob ->
      prefix = prefix(glob)

      if (prefix != "" and String.contains?(text, prefix)) or
           Gatehouse.Glob.match?(glob, String.trim_leading(text, "./")),
         do: {:deny, text, glob}
    end)
  end

  defp literal(command, globs) do
    deny_literal(command, globs) || :allow
  end

  # The literal head of a glob, up to its first wildcard.
  defp prefix(glob) do
    glob |> String.split(["*", "?", "[", "{"], parts: 2) |> hd()
  end
end
