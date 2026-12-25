defmodule Lagrange.Loop.CodeIdentity do
  @moduledoc """
  Whether the watch still runs the build on disk (`coding-loop/FR-310`): the
  loaded modules whose object file differs, with the digest of each file.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Crashes
  alias Lagrange.Loop.Store.Loop

  @recheck 10_000
  @cap_s 30 * 60

  @doc """
  Runs `tick` (`fn state -> state end`) every `wait` milliseconds until this
  process gets `:stop`, and none from the check that finds another build on
  disk: that prints one line, and the process exits `{:shutdown, 75}` once two
  checks in a row read the same build and no loop of `root` runs in this BEAM,
  or 30 minutes after the first. Options: `:stale` (default `Crashes.stale/0`),
  `:recheck` in milliseconds and `:now` (`fn -> DateTime end`).
  """
  @spec watch(Path.t(), non_neg_integer(), (term() -> term()), keyword()) :: :stop
  def watch(root, wait, tick, opts \\ []), do: next(root, wait, tick, opts, nil, nil)

  defp next(root, wait, tick, opts, state, seen) do
    case Keyword.get(opts, :stale, &Crashes.stale/0).() do
      [] ->
        state = tick.(state)
        rest(wait, fn -> next(root, wait, tick, opts, state, nil) end)

      modules ->
        now = Keyword.get(opts, :now, &DateTime.utc_now/0).()
        build = Enum.map(modules, &{&1, digest(&1)})
        {since, last} = seen || {told(modules, now), nil}

        if DateTime.diff(now, since) >= @cap_s or (build == last and not busy?(root)),
          do: exit({:shutdown, 75})

        pause(min(wait, opts[:recheck] || @recheck), fn ->
          next(root, wait, tick, opts, state, {since, build})
        end)
    end
  end

  # The pause after a tick: the first read of the base, made beside it, is ticked
  # on at once, and a lane's exit is the watch's (`Lagrange.Loop.Watch.Beside`).
  defp rest(wait, next) do
    receive do
      :stop -> :stop
      {:beside, :exit, reason} -> exit(reason)
      {:beside, :first, "base"} -> next.()
    after
      wait -> next.()
    end
  end

  defp pause(wait, next) do
    receive do
      :stop -> :stop
    after
      wait -> next.()
    end
  end

  defp told(modules, now) do
    Mix.shell().info(
      "the build on disk is not the one this watch loaded (#{length(modules)} modules, first " <>
        "#{inspect(hd(modules))}); it starts nothing and restarts on the new build"
    )

    now
  end

  defp digest(module) do
    with path when is_list(path) <- :code.which(module),
         {:ok, {_, md5}} <- :beam_lib.md5(path),
         do: md5,
         else: (_ -> nil)
  end

  defp busy?(root) do
    pid = System.pid()

    Loop
    |> Ash.Query.for_read(:live, %{repo_root: root})
    |> Ash.Query.filter(owner == ^pid)
    |> Ash.exists?()
  end
end
