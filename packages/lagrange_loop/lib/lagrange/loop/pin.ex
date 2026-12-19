defmodule Lagrange.Loop.Pin do
  @moduledoc """
  Settings and code from one commit (`coding-loop/FR-319`, `FR-569`).
  Before the watch moves its checkout onto a commit whose `mix.lock` pins
  other Lagrange code than its BEAM runs, it keeps one `pin:<branch>` item,
  moves the checkout, runs `mix deps.get` and exits 75 so its service
  starts it on the new pin; a commit whose `mix.lock` differs otherwise does
  the same without the item. A failed `deps.get` moves the checkout back,
  holds the tick and keeps the item. Settings the running code rejects are
  one reason and the same item. A checkout whose `mix.lock` pins other
  Lagrange code than the BEAM runs, whoever moved it, keeps the item, runs
  `mix deps.get` and exits 75 at the next tick (`coding-loop/FR-1940`). A
  checkout off its local base branch is first checked out on it when clean,
  else the tick holds with the item; a restart onto the same two pins as the
  last one holds with the item instead of exiting (`coding-loop/FR-2258`).
  A watch on a runtime copy (`Lagrange.Loop.Runtime.copy/2`) switches it
  (`Lagrange.Loop.Runtime.switch/2`) where another runs `mix deps.get`.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Config, Git, Inbox, Runtime, ServiceUnit}

  @doc "The git ref of `dep` the `mix.lock` text `lock` pins; `nil` when it pins none."
  @spec of(String.t() | nil, String.t()) :: String.t() | nil
  def of(lock, dep \\ "lagrange") do
    case git(lock, dep) do
      {_url, sha} -> sha
      nil -> nil
    end
  end

  @doc "The URL and git ref of `dep` in the `mix.lock` text `lock`; `nil` when it pins none."
  @spec git(String.t() | nil, String.t()) :: {String.t(), String.t()} | nil
  def git(nil, _dep), do: nil

  def git(lock, dep) do
    case Regex.run(~r/"#{Regex.escape(dep)}": \{:git, "([^"]*)", "([0-9a-f]+)"/, lock) do
      [_, url, sha] -> {url, sha}
      nil -> nil
    end
  end

  @doc """
  The pin of the code this BEAM runs, read once: the `:pin` option, the
  commit of the runtime copy it runs (`Runtime.copy/2`), or `root`'s
  `mix.lock`.
  """
  @spec running(Path.t(), keyword()) :: String.t() | nil
  def running(root, opts) do
    Keyword.get_lazy(opts, :pin, fn ->
      key = {__MODULE__, root}

      case :persistent_term.get(key, :unread) do
        :unread ->
          pin =
            case Runtime.copy(root) do
              nil -> root |> Path.join("mix.lock") |> File.read() |> lock() |> of()
              dir -> Runtime.commit(dir)
            end

          :persistent_term.put(key, pin)
          pin

        pin ->
          pin
      end
    end)
  end

  defp lock({:ok, text}), do: text
  defp lock(_), do: nil

  @doc """
  Moves `root`'s base `base` by `pending` (`Git.pending/2`): `{:ok,
  result}` with `Git.advance/3`'s result when the commit it moves to has
  the base's `mix.lock`. A commit with another pin keeps the item; it, or
  one with another `mix.lock`, moves the checkout, runs `:deps_get` (`fn
  root -> :ok | {:error, output} end`, default `mix deps.get`, or
  `Runtime.switch/2` on a runtime copy) and exits
  `{:shutdown, 75}`; a failed one moves the checkout back, keeps the item
  and returns `{:held, {"mix.lock", reason}}`. A checkout left at another
  pin than the running one does the same without the move and the rewind.
  """
  @spec advance(Path.t(), String.t(), term(), keyword()) :: {:ok, term()} | {:held, tuple()}
  def advance(root, base, pending, opts) do
    with :ok <- on_base(root, base),
         {:behind, _upstream, up} <- pending,
         text = lock(Git.run(root, ["show", up <> ":mix.lock"])),
         {kind, reason} <- why(root, base, up, text, running(root, opts)) do
      move(root, base, pending, {up, kind, reason}, opts)
    else
      {:held, _} = held -> held
      _ -> checkout(root, base, Git.advance(root, base, pending), opts)
    end
  end

  # coding-loop/FR-2258: a checkout off its local base branch goes back on it when clean, else holds.
  defp on_base(root, base) do
    with sha when is_binary(sha) <- Git.commit(root, "refs/heads/" <> base),
         head when head != {:ok, base} <- Git.run(root, ["symbolic-ref", "-q", "--short", "HEAD"]) do
      at = "the watch checkout #{root} is at #{short(Git.commit(root, "HEAD"))}, off #{base}"

      result =
        if Git.run(root, ["status", "--porcelain", "--untracked-files=no"]) == {:ok, ""},
          do: Git.run(root, ["checkout", "-q", base]),
          else: {:error, {1, "it has uncommitted changes"}}

      case result do
        {:ok, _} ->
          :ok

        {:error, {_, out}} ->
          reason =
            "#{at}, and is not put back on #{base}: #{tail(out)}; the watch holds until the " <>
              "checkout is on #{base}"

          item(root, base, reason, config(root))
          {:held, {"HEAD", reason}}
      end
    else
      _ -> :ok
    end
  end

  defp short(nil), do: "none"
  defp short(sha), do: String.slice(sha, 0, 12)

  defp checkout(root, base, result, opts) do
    pin = root |> Path.join("mix.lock") |> File.read() |> lock() |> of()
    running = running(root, opts)

    if pin == running do
      {:ok, result}
    else
      reason =
        "the checkout of #{base} pins Lagrange #{pin || "none"} and the watch runs " <>
          "#{running || "none"}: it runs mix deps.get and restarts on the new pin"

      item(root, base, reason, config(root))

      case Keyword.get(opts, :deps_get, &prepare/1).(root) do
        :ok ->
          restart(root, base, reason, opts)

        {:error, out} ->
          failed = reason <> "; mix deps.get failed, the next tick tries again:\n" <> tail(out)
          item(root, base, failed, config(root))
          {:held, {"mix.lock", failed}}
      end
    end
  end

  defp why(root, base, up, text, running) do
    new = of(text)
    at = "#{String.slice(up, 0, 12)} on #{base}"

    cond do
      new != running ->
        {:pin,
         "#{at} pins Lagrange #{new || "none"} and the watch runs #{running || "none"}: it " <>
           "moves the checkout, runs mix deps.get and restarts on the new pin"}

      text != lock(Git.run(root, ["show", "refs/heads/#{base}:mix.lock"])) ->
        {:lock,
         "#{at} changes mix.lock: it moves the checkout, runs mix deps.get and restarts on " <>
           "the new dependencies"}

      true ->
        :same
    end
  end

  defp move(root, base, pending, {up, kind, reason}, opts) do
    old = Git.commit(root, "refs/heads/" <> base)
    if kind == :pin, do: item(root, base, reason, config(root))
    Git.advance(root, base, pending)

    result =
      if Git.commit(root, "HEAD") == up,
        do: Keyword.get(opts, :deps_get, &prepare/1).(root),
        else: {:error, "the checkout did not move to #{String.slice(up, 0, 12)}"}

    case result do
      :ok when kind == :pin ->
        restart(root, base, reason, opts)

      :ok ->
        exit({:shutdown, 75})

      {:error, out} ->
        Git.rewind(root, base, old)

        failed =
          reason <>
            "; mix deps.get failed, the checkout stays at #{String.slice(old, 0, 12)} and the " <>
            "next tick tries again:\n" <> tail(out)

        item(root, base, failed, config(root))
        {:held, {"mix.lock", failed}}
    end
  end

  @doc """
  Runs `fun`, a read of the product's settings: `{:ok, value}`, or, when
  the running code rejects them with any exception, the
  `pin:<base>` item, the `settings-unreadable:<repo>` alert naming the
  base's commit (`coding-loop/FR-10243`) and
  `{:held, {".gatehouse.exs", reason}}`.
  """
  @spec settings(Path.t(), String.t(), (-> value)) :: {:ok, value} | {:held, tuple()}
        when value: term()
  def settings(root, base, fun) do
    {:ok, fun.()}
  rescue
    e ->
      reason =
        "the loop settings on #{base} are not readable by the running code: " <>
          Exception.message(e)

      item(root, base, reason, [])
      unreadable(root, base, reason)
      {:held, {".gatehouse.exs", reason}}
  end

  @doc "Closes the `pin:` and `settings-unreadable:` items of `root`: the watch reads its settings with its own code."
  @spec settled(Path.t()) :: :ok
  def settled(root) do
    Inbox.close(root, "pin:")
    Inbox.close(root, unreadable_key(root))
  end

  defp unreadable_key(root),
    do: "settings-unreadable:" <> Lagrange.Loop.Steward.Repository.name(root)

  defp unreadable(root, base, reason) do
    commit = Git.commit(root, "refs/heads/" <> base)
    text = "commit #{commit} on #{base}: " <> reason

    Inbox.alert(root, [], %{
      kind: "settings",
      addressee: "orchestrator",
      reason: text,
      evidence: ".gatehouse.exs at #{commit}",
      key: unreadable_key(root),
      data: %{"commit" => commit}
    })

    Inbox.revise(root, unreadable_key(root), text, %{"commit" => commit})
  end

  @doc "The decision of a tick `settings/3` or `advance/4` held: nothing starts, one reason waits."
  @spec held(Path.t(), {String.t(), String.t()}) :: map()
  def held(root, waiting) do
    %{
      start: [],
      plan: [],
      waiting: [waiting],
      commit: Git.commit(root, "HEAD") || "",
      loops: [],
      rows: [],
      view: nil,
      staging: nil
    }
  end

  # coding-loop/FR-2258: a restart onto the pins of the last one, still apart, holds instead.
  defp restart(root, base, reason, opts) do
    pin = root |> Path.join("mix.lock") |> File.read() |> lock() |> of()
    restart = %{"restart" => %{"checkout" => pin, "running" => running(root, opts)}}

    if Enum.any?(Inbox.rows(root), &(&1.key == key(base) and &1.data == restart)) do
      stood =
        reason <>
          "; the last restart was onto the same pins and the watch still runs " <>
          "#{running(root, opts) || "none"}: it holds without restarting until the pins meet"

      Inbox.revise(root, key(base), stood, restart)
      {:held, {"mix.lock", stood}}
    else
      Inbox.revise(root, key(base), reason, restart)
      exit({:shutdown, 75})
    end
  end

  defp key(base), do: "pin:" <> base

  defp item(root, base, reason, config) do
    Inbox.alert(root, config, %{
      kind: "pin",
      addressee: "orchestrator",
      reason: reason,
      evidence: "mix.lock and .gatehouse.exs on #{base}",
      key: key(base)
    })

    Inbox.revise(root, key(base), reason)
  end

  defp config(root) do
    Config.load(root)
  rescue
    ArgumentError -> []
  end

  @doc """
  Runs `mix deps.get` in `root` with the watch's mix (`ServiceUnit.mix/1` of
  `elixir_lib`, `coding-loop/FR-2236`), never a `mix` found on `PATH`: `:ok`,
  or `{:error, output}`.
  """
  @spec deps_get(Path.t(), Path.t()) :: :ok | {:error, String.t()}
  def deps_get(root, elixir_lib \\ to_string(:code.lib_dir(:elixir))) do
    with {:ok, mix} <- ServiceUnit.mix(elixir_lib) do
      case Lagrange.Loop.Spawn.cmd(mix, ["deps.get"],
             cd: root,
             stderr_to_stdout: true,
             deadline: 3_600_000
           ) do
        {_, 0} -> :ok
        {out, _} -> {:error, out}
      end
    end
  rescue
    e in ErlangError -> {:error, Exception.message(e)}
  end

  # coding-loop/FR-10244: a watch on a runtime copy moves to a copy of the new pin.
  defp prepare(root) do
    if Runtime.copy(root), do: Runtime.switch(root), else: deps_get(root)
  end

  @doc "The last ten lines of a command's output."
  @spec tail(String.t()) :: String.t()
  def tail(out), do: out |> String.split("\n", trim: true) |> Enum.take(-10) |> Enum.join("\n")
end
