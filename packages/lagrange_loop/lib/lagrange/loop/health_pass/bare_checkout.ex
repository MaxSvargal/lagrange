defmodule Lagrange.Loop.HealthPass.BareCheckout do
  @moduledoc """
  The loop checkouts the units collector found marked bare
  (`deployment/FR-2625`): the `bare-ACCOUNT.txt` lines, `repaired PATH` or
  `unrepaired PATH REASON`. Each is a `bare:PATH` finding: a checkout with
  `core.bare = true` refuses every commit of its loop, and the collector's
  repair hides the cause, a `git init` some test or script
  ran under that checkout's `GIT_DIR`.
  """
  @moduledoc tier: :internal

  @doc "The findings of the collector's directory `dir`, `[]` for none."
  @spec findings(Path.t() | nil) :: [map()]
  def findings(nil), do: []

  def findings(dir) do
    for file <- Path.wildcard(Path.join(dir, "bare-*.txt")),
        line <- file |> File.read!() |> String.split("\n", trim: true),
        finding <- [check(String.split(line, " ", parts: 3), file)],
        finding != nil,
        do: finding
  end

  defp check(["repaired", path], file),
    do:
      finding(
        path,
        "#{path} had core.bare = true, which refused every commit of its loop; the collector set it back to false",
        file
      )

  defp check(["unrepaired", path | reason], file),
    do:
      finding(
        path,
        "#{path} has core.bare = true, which refuses every commit of its loop, and the collector could not " <>
          "set it back: #{Enum.join(reason, " ")}",
        file
      )

  defp check(_other, _file), do: nil

  defp finding(path, cause, file) do
    %{
      key: "bare:" <> path,
      cause: cause,
      evidence: "#{file}; git -C #{path} config --show-origin core.bare",
      act:
        "find the run that made it bare: a test or script ran `git init --bare` with no path, or any `git init` in a " <>
          "linked worktree's hook, under this checkout's GIT_DIR; with it unrepaired, run " <>
          "`git -C #{path} config core.bare false` as the checkout's account"
    }
  end
end
