defmodule Lagrange.Loop.BaseProof do
  @moduledoc """
  One proof of a base commit per machine (`coding-loop/FR-260`). A loop's
  preflight proves its base holding `<dir>/<sha>` through
  `Lagrange.Loop.TurnSlots.take_one/1` and leaves a red verdict in
  `<sha>.red`; the green proof names the commit it proves and its process
  in its mirror's `lagrange-green-proving`. A preflight that finds either
  at its base waits for it and reads the verdict instead of proving again.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.TurnSlots

  @poll 1_000

  @doc false
  @spec prover(Path.t(), Path.t() | nil, String.t()) :: String.t() | nil
  def prover(dir, mirror, sha) do
    cond do
      green_proving?(mirror, sha) -> "the green proof"
      TurnSlots.held?(Path.join(dir, sha)) -> "another loop's preflight"
      true -> nil
    end
  end

  @doc false
  @spec mirror(Path.t(), String.t()) :: Path.t() | nil
  def mirror(root, base) do
    with remote = remote(root, base),
         {url, 0} <-
           System.cmd("git", ["remote", "get-url", remote], cd: root, stderr_to_stdout: true),
         path = Path.expand(String.trim(url), root),
         true <- File.dir?(path) do
      path
    else
      _ -> nil
    end
  end

  defp remote(root, base) do
    case String.split(base, "/", parts: 2) do
      [remote, _branch] ->
        remote

      [branch] ->
        case System.cmd("git", ["config", "--get", "branch.#{branch}.remote"], cd: root) do
          {remote, 0} -> String.trim(remote)
          _ -> "origin"
        end
    end
  end

  @doc """
  The reasons `prove` returns, run as the one prover of `sha`, or, while
  another prover holds it, the verdict that prover leaves: none when
  `proven` holds after it, its red reason, or a proof of our own when it
  left neither. `opts`: `:mirror`, `:proven` (`fn -> boolean end`),
  `:prove` (`fn -> reasons end`), `:waiting` (`fn prover -> any end`) and
  `:poll` (ms).
  """
  @spec once(Path.t(), String.t(), keyword()) :: [String.t()]
  def once(dir, sha, opts) do
    path = Path.join(dir, sha)
    mirror = opts[:mirror]

    cond do
      green_proving?(mirror, sha) ->
        opts[:waiting].("the green proof")
        await(fn -> green_proving?(mirror, sha) end, opts)
        green_verdict(mirror, sha) || once(dir, sha, opts)

      slot = TurnSlots.take_one(path) ->
        prove(slot, opts[:prove])

      true ->
        opts[:waiting].("another loop's preflight")
        await(fn -> TurnSlots.held?(path) end, opts)

        cond do
          opts[:proven].() -> []
          red = read_red(path) -> [red]
          true -> once(dir, sha, opts)
        end
    end
  end

  defp prove(slot, prove) do
    File.rm(slot <> ".red")
    reasons = prove.()
    if reasons != [], do: File.write!(slot <> ".red", Enum.join(reasons, "\n"))
    reasons
  after
    File.rm(slot)
  end

  defp read_red(path) do
    case File.read(path <> ".red") do
      {:ok, text} -> text
      {:error, _} -> nil
    end
  end

  defp await(busy?, opts) do
    if busy?.() do
      Process.sleep(opts[:poll] || @poll)
      await(busy?, opts)
    end
  end

  defp green_proving?(nil, _sha), do: false

  defp green_proving?(mirror, sha) do
    with {:ok, body} <- File.read(Path.join(mirror, "lagrange-green-proving")),
         [^sha, pid] <- String.split(String.trim(body), "\t", parts: 2) do
      TurnSlots.os_alive?(pid)
    else
      _ -> false
    end
  end

  defp green_verdict(mirror, sha) do
    cond do
      green_covers?(mirror, sha) ->
        []

      reason = failed(mirror, sha) ->
        [
          "the base #{String.slice(sha, 0, 8)} is red: the green proof of it failed, #{reason}"
        ]

      true ->
        nil
    end
  end

  defp green_covers?(mirror, sha) do
    match?(
      {_, 0},
      System.cmd(
        "git",
        ["--git-dir", mirror, "merge-base", "--is-ancestor", sha, "refs/heads/green"],
        stderr_to_stdout: true
      )
    )
  end

  defp failed(mirror, sha) do
    with {:ok, body} <- File.read(Path.join(mirror, "lagrange-green-failed")),
         [^sha, reason] <- String.split(String.trim(body), "\t", parts: 2) do
      reason
    else
      _ -> nil
    end
  end
end
