defmodule Lagrange.Loop.HealthPass.LoopCheckout do
  @moduledoc """
  The loop checkouts the units collector found off their base
  (`deployment/FR-2767`): the `checkout-ACCOUNT.txt` lines, `off PATH HEAD
  BRANCH` or `ahead PATH COUNT`. Each is a `checkout:PATH` finding: the
  watch moves its base under a checkout that is not on it, so the work tree
  goes stale, and a commit only the checkout holds never reaches the mirror.
  """
  @moduledoc tier: :internal

  @doc "The findings of the collector's directory `dir`, `[]` for none."
  @spec findings(Path.t() | nil) :: [map()]
  def findings(nil), do: []

  def findings(dir) do
    for file <- Path.wildcard(Path.join(dir, "checkout-*.txt")),
        line <- file |> File.read!() |> String.split("\n", trim: true),
        finding <- [check(String.split(line, " "), file)],
        finding != nil,
        do: finding
  end

  defp check(["off", path, head, branch], file),
    do:
      finding(
        "off:" <> path,
        "#{path} is #{if head == "detached", do: "on a detached HEAD", else: "on #{head}"}, not on its base " <>
          "#{branch}; the watch moves #{branch} under it and its work tree goes stale",
        "#{file}; git -C #{path} status -sb",
        "the next converge puts a clean checkout on #{branch} (deployment/FR-253); a dirty one is named " <>
          "in its output: move the change to a work checkout and push it to the mirror"
      )

  defp check(["ahead", path, count], file),
    do:
      finding(
        "ahead:" <> path,
        "#{path} holds #{count} commit(s) its mirror lacks; a commit belongs in a work checkout pushed to the mirror",
        "#{file}; git -C #{path} log --oneline HEAD --not --remotes=origin",
        "push the commits from a work checkout to the mirror, or keep them under refs/kept/ and put the " <>
          "checkout back on the mirror's branch"
      )

  defp check(_other, _file), do: nil

  defp finding(key, cause, evidence, act),
    do: %{key: "checkout:" <> key, cause: cause, evidence: evidence, act: act}
end
