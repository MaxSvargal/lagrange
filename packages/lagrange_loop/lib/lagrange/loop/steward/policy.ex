defmodule Lagrange.Loop.Steward.Policy do
  @moduledoc """
  The steward's policy file (`coding-loop/FR-365`, design D1): the owner's
  grants as data, read as literals and never evaluated; `priv/steward.example.exs`
  is an example. An entry allows one action for one repository on the
  stream rows its `trigger` matches, each key a row field and each value
  the text it must hold or a list of texts it may hold; `limits` carries
  `roles` for a converge, `answer` or `options` for an answer,
  `duplicate_ratio` for an approval of a draft (`coding-loop/FR-594`), and `rule`
  (with `per_run`, and `hold_days` for `waits_on_change`) for an answer or a close by a rule of
  `Lagrange.Loop.Steward.AskRules` (`coding-loop/FR-1653`, `FR-1654`). `backlog`
  names the repositories whose finished changes the daily backlog pass
  archives (`Lagrange.Loop.Steward.Backlog`). A file
  that is missing, does not parse, holds anything but literals, or holds
  an unknown key or action is an error, and the steward allows nothing.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Steward.AskRules

  @default "/etc/lagrange/steward.exs"
  @actions ~w(answer close rerun land converge deploy approve)a
  @caps ~w(turns_per_day tokens_per_day answers_per_day action_timeout_seconds)a
  @entry_keys ~w(id action repo trigger limits)a
  @wake_floors ~w(wakes_per_day_floor tokens_per_wake_floor)a
  @timeout 30 * 60

  @type entry :: %{
          id: String.t(),
          action: atom(),
          repo: String.t(),
          trigger: %{String.t() => [String.t()]},
          limits: keyword()
        }
  @type t :: %{
          caps: %{atom() => number() | nil},
          entries: [entry()],
          backlog: [String.t()],
          wakes: %{
            orchestrator: [String.t()],
            wakes_per_day_floor: number() | nil,
            tokens_per_wake_floor: number() | nil
          }
        }

  @doc "The policy path: `opts[:policy]`, else the host's `/etc/lagrange/steward.exs`."
  @spec path(keyword()) :: Path.t()
  def path(opts), do: opts[:policy] || @default

  @doc "The policy at `path`, or `{:error, reason}`."
  @spec read(Path.t()) :: {:ok, t()} | {:error, String.t()}
  def read(path) do
    with {:ok, text} <- file(path),
         {:ok, ast} <- quoted(text),
         {:ok, data} <- literal(ast),
         {:ok, top} <- keyword(data, "the file", [:caps, :allow, :wakes, :backlog]),
         {:ok, caps} <- caps(Keyword.get(top, :caps, [])),
         {:ok, entries} <- entries(Keyword.get(top, :allow, [])),
         {:ok, wakes} <- wakes(Keyword.get(top, :wakes, [])),
         {:ok, backlog} <- backlog(Keyword.get(top, :backlog, [])) do
      {:ok, %{caps: caps, entries: entries, wakes: wakes, backlog: backlog}}
    end
  end

  @doc "The entries of `policy` for repository `repo` whose trigger matches `row`."
  @spec matching(t(), String.t(), map()) :: [entry()]
  def matching(policy, repo, row),
    do: Enum.filter(policy.entries, &(&1.repo == repo and matches?(&1.trigger, row)))

  @doc "The per-action timeout of `policy` in milliseconds."
  @spec timeout_ms(t()) :: pos_integer()
  def timeout_ms(policy), do: round((policy.caps.action_timeout_seconds || @timeout) * 1000)

  defp matches?(trigger, row),
    do: Enum.all?(trigger, fn {field, values} -> to_text(row[field]) in values end)

  defp to_text(nil), do: nil
  defp to_text(value) when is_binary(value), do: value
  defp to_text(value), do: to_string(value)

  defp file(path) do
    case File.read(path) do
      {:ok, text} -> {:ok, text}
      {:error, reason} -> {:error, "cannot read: #{:file.format_error(reason)}"}
    end
  end

  defp quoted(text) do
    case Code.string_to_quoted(text) do
      {:ok, ast} ->
        {:ok, ast}

      {:error, {meta, message, token}} ->
        {:error, "line #{line(meta)}: #{format(message)}#{token}"}
    end
  end

  defp line(meta) when is_list(meta), do: Keyword.get(meta, :line, "?")
  defp line(line), do: line

  defp format({prefix, suffix}), do: "#{prefix}#{suffix}"
  defp format(message), do: to_string(message)

  # The literal the quoted form stands for; a call of any kind is refused.
  defp literal(ast) do
    {:ok, walk(ast)}
  catch
    {:not_data, form} -> {:error, "holds #{Macro.to_string(form)}, which is not data"}
  end

  defp walk(list) when is_list(list), do: Enum.map(list, &walk/1)
  defp walk({a, b}), do: {walk(a), walk(b)}
  defp walk({:%{}, _, pairs}), do: Map.new(pairs, fn {k, v} -> {walk(k), walk(v)} end)
  defp walk({:-, _, [n]}) when is_number(n), do: -n
  defp walk({:__block__, _, [one]}), do: walk(one)
  defp walk(value) when is_binary(value) or is_number(value) or is_atom(value), do: value
  defp walk(other), do: throw({:not_data, other})

  defp keyword(data, what, keys) do
    cond do
      not Keyword.keyword?(data) ->
        {:error, "#{what} is not a keyword list"}

      (unknown = Keyword.keys(data) -- keys) != [] ->
        {:error, "#{what} holds the unknown key(s) #{Enum.map_join(unknown, ", ", &inspect/1)}"}

      true ->
        {:ok, data}
    end
  end

  # `coding-loop/FR-369`: the sessions that are the
  # orchestrator, whose host-started turns are wakes, and the floors the
  # weekly item stops at.
  defp wakes(data) do
    with {:ok, w} <- keyword(data, "wakes", [:orchestrator | @wake_floors]) do
      sessions = Keyword.get(w, :orchestrator, [])

      cond do
        not (is_list(sessions) and Enum.all?(sessions, &is_binary/1)) ->
          {:error, "wakes: orchestrator is #{inspect(sessions)}, not a list of session names"}

        bad = Enum.find(@wake_floors, &(w[&1] != nil and not (is_number(w[&1]) and w[&1] > 0))) ->
          {:error, "wakes: #{bad} is #{inspect(w[bad])}, not a positive number"}

        true ->
          {:ok, Map.new(@wake_floors, &{&1, w[&1]}) |> Map.put(:orchestrator, sessions)}
      end
    end
  end

  defp backlog(repos) do
    if is_list(repos) and Enum.all?(repos, &is_binary/1),
      do: {:ok, repos},
      else: {:error, "backlog is #{inspect(repos)}, not a list of repository names"}
  end

  defp caps(data) do
    with {:ok, caps} <- keyword(data, "caps", @caps) do
      case Enum.find(caps, fn {_, v} -> not (is_number(v) and v > 0) end) do
        nil -> {:ok, Map.new(@caps, &{&1, caps[&1]})}
        {key, v} -> {:error, "caps: #{key} is #{inspect(v)}, not a positive number"}
      end
    end
  end

  defp entries(list) when is_list(list) do
    list
    |> Enum.with_index(1)
    |> Enum.reduce_while({:ok, []}, fn {data, n}, {:ok, acc} ->
      case entry(data, "allow entry #{n}") do
        {:ok, entry} -> {:cont, {:ok, [entry | acc]}}
        error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, entries} -> unique(Enum.reverse(entries))
      error -> error
    end
  end

  defp entries(_), do: {:error, "allow is not a list"}

  defp unique(entries) do
    case entries |> Enum.frequencies_by(& &1.id) |> Enum.find(fn {_, n} -> n > 1 end) do
      nil -> {:ok, entries}
      {id, _} -> {:error, "allow names the entry id #{inspect(id)} twice"}
    end
  end

  defp entry(data, what) do
    with {:ok, kw} <- keyword(data, what, @entry_keys),
         {:ok, id} <- text(kw[:id], "#{what}: id"),
         {:ok, repo} <- text(kw[:repo], "#{what}: repo"),
         {:ok, action} <- action(kw[:action], what),
         {:ok, trigger} <- trigger(kw[:trigger], what),
         {:ok, limits} <- limits(kw[:limits] || [], what),
         :ok <- rule(action, limits, what) do
      {:ok, %{id: id, action: action, repo: repo, trigger: trigger, limits: limits}}
    end
  end

  defp text(value, _what) when is_binary(value) and value != "", do: {:ok, value}
  defp text(value, what), do: {:error, "#{what} is #{inspect(value)}, not a text"}

  defp action(action, _what) when action in @actions, do: {:ok, action}

  defp action(action, what),
    do:
      {:error,
       "#{what}: action #{inspect(action)} is none of #{Enum.map_join(@actions, ", ", &inspect/1)}"}

  defp trigger(data, what) do
    with true <- Keyword.keyword?(data) and data != [],
         pairs = Enum.map(data, fn {k, v} -> {Atom.to_string(k), texts(v)} end),
         false <- Enum.any?(pairs, fn {_, v} -> v == :error end) do
      {:ok, Map.new(pairs)}
    else
      _ -> {:error, "#{what}: trigger is not a keyword list of field texts"}
    end
  end

  defp texts(value) when is_binary(value), do: [value]

  defp texts(values) when is_list(values) and values != [],
    do: if(Enum.all?(values, &is_binary/1), do: values, else: :error)

  defp texts(_), do: :error

  defp rule(action, limits, what) do
    known = if action == :close, do: AskRules.closes(), else: AskRules.answers()

    cond do
      limits[:rule] == nil and action != :close ->
        :ok

      action not in [:answer, :close] ->
        {:error, "#{what}: a rule needs an answer or a close"}

      limits[:rule] in known ->
        per_run(limits[:per_run], what)

      true ->
        {:error, "#{what}: rule #{inspect(limits[:rule])} is none of #{Enum.join(known, ", ")}"}
    end
  end

  defp per_run(nil, _what), do: :ok
  defp per_run(n, _what) when is_integer(n) and n > 0, do: :ok
  defp per_run(n, what), do: {:error, "#{what}: per_run is #{inspect(n)}, not a positive integer"}

  defp limits(data, what) do
    cond do
      not Keyword.keyword?(data) ->
        {:error, "#{what}: limits is not a keyword list"}

      (ratio = data[:duplicate_ratio]) != nil and not (is_number(ratio) and ratio > 0) ->
        {:error, "#{what}: duplicate_ratio is #{inspect(ratio)}, not a positive number"}

      true ->
        {:ok, data}
    end
  end
end
