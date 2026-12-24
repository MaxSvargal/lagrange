defmodule Lagrange.Loop.ClientHandoff do
  @moduledoc """
  An orchestrator client's hand-off to a fresh session (`coding-loop/FR-198`). `check/3`
  answers whether one is due from the facts the session reports (a
  compaction, its context size, its start) and the loop's `landed` events
  since that start, against `loop: [orchestrator: [handoff: [...]]]`, a
  `nil` setting turning its trigger off. `hand_off/4` writes the person's
  `plan` entry `next:<person>` and returns the brief's `state-hash:` and the
  command that starts the fresh session. It takes no lock and changes
  nothing for another person's client.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Orchestrator
  alias Lagrange.Loop.Store.Event

  @skill "gatehouse-openspec:lagrange-orchestrator"

  @type facts :: %{
          optional(:compacted) => boolean(),
          optional(:context_tokens) => non_neg_integer() | nil,
          optional(:since) => DateTime.t() | nil
        }

  @doc """
  `{due, line}` for `root` and the session's `facts`: `due` is
  `:compaction`, `:context`, `:landings` or `:none`, checked in that order,
  and `line` the `due:` line with its figures. Options: `:base`, as
  `Lagrange.Loop.Orchestrator.config/2`.
  """
  @spec check(Path.t(), facts(), keyword()) ::
          {:compaction | :context | :landings | :none, String.t()}
  def check(root, facts, opts \\ []) do
    settings = Orchestrator.config(root, opts)[:orchestrator][:handoff]
    tokens = facts[:context_tokens]
    since = facts[:since]
    landings = if since, do: landings(root, since)

    cond do
      settings[:on_compaction] == true and facts[:compacted] == true ->
        {:compaction, "due: compaction: the session reports a compaction"}

      is_integer(settings[:context_tokens]) and is_integer(tokens) and
          tokens >= settings[:context_tokens] ->
        {:context, "due: context: #{tokens} tokens of #{settings[:context_tokens]}"}

      is_integer(settings[:landings]) and is_integer(landings) and
          landings >= settings[:landings] ->
        {:landings,
         "due: landings: #{landings} of #{settings[:landings]} since #{DateTime.to_iso8601(since)}"}

      true ->
        {:none, "due: none (" <> figures(settings, facts, landings) <> ")"}
    end
  end

  @doc """
  Hands `person`'s client off: writes the `plan` entry `next:<person>` with
  `next`, records a `handoff` event with `reason`, and returns the brief's
  state hash and the `resume:` command. Options as
  `Lagrange.Loop.Orchestrator.put/5`, plus `:base`. A coder or the runner
  is refused.
  """
  @spec hand_off(Path.t(), String.t(), String.t(), keyword()) ::
          {:ok, %{hash: String.t(), resume: String.t()}} | {:error, String.t()}
  def hand_off(root, reason, next, opts \\ []) do
    by = Orchestrator.by(opts)
    put_opts = [person: by.person, surface: by.surface, session: by.session, rev: :current]

    with :ok <- Orchestrator.client("handoff"),
         {:ok, _entry} <- Orchestrator.put(root, "plan", "next:" <> by.person, next, put_opts) do
      Ash.create!(
        Event,
        %{
          repo_root: root,
          kind: "handoff",
          data: %{
            "person" => by.person,
            "surface" => by.surface,
            "session" => by.session,
            "reason" => reason
          }
        },
        action: :record
      )

      release(root, by.session)
      brief = Orchestrator.brief(root, Keyword.take(opts, [:base]))
      {:ok, %{hash: brief.hash, resume: resume(root)}}
    end
  end

  @doc """
  Marks `session` of `root` an orchestrator client for the plugin's hook:
  its client file `gatehouse/orchestrator-client-<session>` under the git
  common directory, holding the time of its first brief, and beside it
  `gatehouse/orchestrator-handoff.json`, the exported `handoff:` settings
  and `window_tokens`, the window size (`coding-loop/FR-753`), the hook
  reads without Elixir. Nothing for a session with no id.
  """
  @spec register(Path.t(), String.t() | nil, keyword()) :: :ok
  def register(root, session, opts \\ []) do
    with path when is_binary(path) <- client_file(root, session) do
      File.mkdir_p!(Path.dirname(path))
      if not File.exists?(path), do: File.write!(path, DateTime.to_iso8601(now()) <> "\n")
      orchestrator = Orchestrator.config(root, opts)[:orchestrator]

      settings =
        orchestrator[:handoff]
        |> Map.new()
        |> Map.put(:window_tokens, orchestrator[:window][:tokens])

      File.write!(
        Path.join(Path.dirname(path), "orchestrator-handoff.json"),
        JSON.encode!(settings)
      )
    end

    :ok
  end

  @doc "The time `session` of `root` first ran the brief, from its client file, or nil."
  @spec started_at(Path.t(), String.t() | nil) :: DateTime.t() | nil
  def started_at(root, session) do
    with path when is_binary(path) <- client_file(root, session),
         {:ok, text} <- File.read(path),
         {:ok, at, _} <- DateTime.from_iso8601(String.trim(text)) do
      at
    else
      _ -> nil
    end
  end

  # A hand-off ends the session as a client: its file and the hook's
  # once-per-trigger markers go, so the hook is silent for it.
  defp release(root, session) do
    with path when is_binary(path) <- client_file(root, session) do
      Enum.each([path | Path.wildcard(path <> ".*")], &File.rm/1)
    end
  end

  @doc "The client file of `session` under `root`'s git common directory, or nil."
  @spec client_file(Path.t(), String.t() | nil) :: Path.t() | nil
  def client_file(_root, session) when session in [nil, ""], do: nil

  def client_file(root, session) do
    if session =~ ~r/^[A-Za-z0-9_-]+$/ do
      case Lagrange.Loop.Git.run(root, ["rev-parse", "--path-format=absolute", "--git-common-dir"]) do
        {:ok, common} ->
          Path.join([String.trim(common), "gatehouse", "orchestrator-client-" <> session])

        _ ->
          nil
      end
    end
  end

  defp now, do: DateTime.utc_now() |> DateTime.truncate(:second)

  @doc "The command that starts a fresh agent session in `root` from the brief."
  @spec resume(Path.t()) :: String.t()
  def resume(root) do
    prompt =
      "Use the #{@skill} skill. Run mix lagrange.loop brief --orchestrator first: " <>
        "it is the only state to read."

    "cd #{quote_arg(root)} && claude #{quote_arg(prompt)}"
  end

  defp landings(root, since) do
    Event
    |> Ash.Query.filter(repo_root == ^root and kind == "landed" and inserted_at > ^since)
    |> Ash.count!()
  end

  defp figures(settings, facts, landings) do
    [
      if(settings[:on_compaction] != true, do: "compaction off"),
      case {settings[:context_tokens], facts[:context_tokens]} do
        {nil, _} -> "context off"
        {limit, nil} -> "context unreported of #{limit}"
        {limit, tokens} -> "context #{tokens} of #{limit}"
      end,
      case {settings[:landings], landings} do
        {nil, _} -> "landings off"
        {limit, nil} -> "landings unreported of #{limit}: no session start"
        {limit, n} -> "landings #{n} of #{limit}"
      end
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(", ")
  end

  defp quote_arg(text), do: "'" <> String.replace(text, "'", "'\\''") <> "'"
end
