defmodule Lagrange.Loop.Inputs do
  @moduledoc """
  A loop's pinned inputs (`coding-loop/FR-298`): the commit of its base and
  the sha256 of `mix.lock` and of `.gatehouse.exs` at that commit, stored on
  the loop at its start. The pin moves only forward, to the newest commit of
  the base the loop's branch holds.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Config, Git}
  alias Lagrange.Loop.Store.Loop

  @doc "The pin of `commit` in `root`: `%{commit, lock, config}`, a hash nil when the commit holds no such file."
  @spec at(Path.t(), String.t() | nil) :: %{
          commit: String.t() | nil,
          lock: String.t() | nil,
          config: String.t() | nil
        }
  def at(_root, nil), do: %{commit: nil, lock: nil, config: nil}

  def at(root, commit) do
    %{
      commit: commit,
      lock: hash(root, commit, "mix.lock"),
      config: hash(root, commit, ".gatehouse.exs")
    }
  end

  defp hash(root, commit, path) do
    case Git.run(root, ["show", "#{commit}:#{path}"], trim: false) do
      {:ok, text} -> sha(text)
      {:error, _} -> nil
    end
  end

  defp sha(text), do: :crypto.hash(:sha256, text) |> Base.encode16(case: :lower)

  @doc """
  Pins the hash of the `mix.lock` that `dir` holds when it differs from the
  pinned one, after `fetch` ran in `dir`: `{old, new, fetched}`, `fetched`
  being `fetch`'s result, or nil when the lock pin stays. A loop with no
  pin is left alone.
  """
  @spec relock(struct(), Path.t(), (Path.t() -> term())) ::
          {String.t() | nil, String.t() | nil, term()} | nil
  def relock(loop, dir, fetch) do
    with {:ok, %{commit: pinned, lock: old} = stored} when is_binary(pinned) <-
           Ash.get(Loop, loop.id),
         new = lock(dir),
         true <- new != old do
      fetched = fetch.(dir)
      Ash.update!(stored, %{lock: new}, action: :relock)
      {old, new, fetched}
    else
      _ -> nil
    end
  end

  defp lock(dir) do
    case File.read(Path.join(dir, "mix.lock")) do
      {:ok, text} -> sha(text)
      {:error, _} -> nil
    end
  end

  @doc """
  Moves the pin of `loop`, and its settings hash (SCR-003), to the newest
  commit of `base` that `HEAD` of `dir` holds, when the pin is a proper
  ancestor of it: `{{old, new}, {old_config, new_config}}`, or nil when the
  pin stays. A loop with no pin is left alone.
  """
  @spec forward(struct(), Path.t(), String.t()) ::
          {{String.t(), String.t()}, {String.t() | nil, String.t() | nil}} | nil
  def forward(loop, dir, base) do
    with {:ok, %{commit: pinned} = stored} when is_binary(pinned) <- Ash.get(Loop, loop.id),
         {:ok, out} <- Git.run(dir, ["merge-base", "HEAD", base]),
         newest = String.trim(out),
         true <- newest != pinned and Git.ancestor?(dir, pinned, newest) do
      config = hash(dir, newest, ".gatehouse.exs")
      Ash.update!(stored, %{commit: newest, config: config}, action: :rebase)
      {{pinned, newest}, {stored.config, config}}
    else
      _ -> nil
    end
  end

  @doc """
  The `loop:` settings of `.gatehouse.exs` at the pinned commit of `loop`
  in `root` (design D4): `{:ok, settings}`, or `{:moved, pinned, found}`
  when that file's hash is not the pinned one. A loop that pins no
  settings reads `root`'s file.
  """
  @spec settings(Path.t(), struct()) ::
          {:ok, keyword()} | {:moved, String.t(), String.t() | nil}
  def settings(root, %{commit: commit, config: pinned})
      when is_binary(commit) and is_binary(pinned) do
    case Git.run(root, ["show", "#{commit}:.gatehouse.exs"], trim: false) do
      {:ok, text} ->
        if sha(text) == pinned,
          do: {:ok, loop_section(root, text)},
          else: {:moved, pinned, sha(text)}

      {:error, _} ->
        {:moved, pinned, nil}
    end
  end

  def settings(root, _loop), do: {:ok, Config.load(root)}

  defp loop_section(root, text) do
    {config, _} = Code.eval_string(text, [], file: Gatehouse.Config.path(root))
    Gatehouse.Config.validate(config)[:loop] || Config.validate([])
  end
end
