defmodule Gatehouse.OpenSpec.ChangeClaim do
  @moduledoc """
  Refreshes the claim on a change, `refs/claims/<change>` on the claims
  remote, that the branch checked out at a checkout holds
  (`coding-loop/FR-344`, `coding-loop/FR-611`): the ref is replaced under its
  lease with the same holder and checkout, the time now, the branch's
  commit as `head` and the claim's `base` kept. `take/3` takes the claim
  for that branch before a task commit (`coding-loop/FR-515`).
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.{IdClaims, Metadata}

  @prefix "refs/claims/"

  @doc "`:ok` when refreshed, `:none` when the branch holds no claim on `change`, `:error` when the remote refused."
  @spec refresh(Path.t(), String.t()) :: :ok | :none | :error
  def refresh(root, change) do
    with remote when is_binary(remote) <- IdClaims.remote(root),
         {:ok, branch} <- git(root, ["symbolic-ref", "--short", "HEAD"]),
         %{branch: ^branch} = info <- IdClaims.info(root, remote, change, @prefix),
         {:ok, head} <- git(root, ["rev-parse", "HEAD"]) do
      fields = [checkout: info.root || "", head: head, base: info.base || head]

      case IdClaims.replace(root, remote, change, branch, info.sha, @prefix, fields) do
        :ok -> :ok
        _ -> :error
      end
    else
      _ -> :none
    end
  end

  @doc """
  Takes the claim on an approved `change` for the branch checked out
  before its task commit (`coding-loop/FR-515`): `:ok` when taken, already
  held by that branch, the change is not approved, or the clone has no
  claims remote; `:deferred` when the remote does not answer, recorded as a `claim_deferred`
  event (`coding-loop/FR-2176`; the lane push takes the claim then);
  `{:error, reason}` naming the holder when another holds it, or when
  HEAD names no branch.
  `openspec` is the OpenSpec root relative to `root`.
  """
  @spec take(Path.t(), String.t(), String.t()) :: :ok | :deferred | {:error, String.t()}
  def take(root, openspec, change) do
    with true <- approved?(Path.join([root, openspec, "changes", change, ".openspec.yaml"])),
         remote when is_binary(remote) <- IdClaims.remote(root) do
      case git(root, ["symbolic-ref", "--short", "HEAD"]) do
        {:ok, branch} -> take(root, remote, change, branch)
        :error -> {:error, "no claim taken: HEAD names no branch"}
      end
    else
      _ -> :ok
    end
  end

  defp take(root, remote, change, branch) do
    main = remote_main(root, remote)
    fields = fields(root, main)

    case IdClaims.claim(root, remote, change, branch, @prefix, fields) do
      :ok ->
        :ok

      :error ->
        defer(root, remote, change, branch)

      :taken ->
        case IdClaims.info(root, remote, change, @prefix) do
          %{branch: ^branch} -> :ok
          nil -> defer(root, remote, change, branch)
          info -> inherit(root, remote, change, branch, info, main, fields)
        end
    end
  end

  defp defer(root, remote, change, branch) do
    Gatehouse.Events.append(
      root,
      "claim_deferred",
      %{"change" => change, "branch" => branch, "remote" => remote},
      source: "change_claim"
    )

    :deferred
  end

  # A claim whose head landed on the remote's main has lapsed
  # (`coding-loop/FR-611`): the next taker replaces it under its lease.
  defp inherit(root, remote, change, branch, info, main, fields) do
    refusal = {:error, "#{change} is claimed by #{info.branch} on #{info.host}"}

    with true <- merged?(root, info, main),
         :ok <- IdClaims.replace(root, remote, change, branch, info.sha, @prefix, fields) do
      :ok
    else
      _ -> refusal
    end
  end

  defp merged?(root, %{head: head, base: base}, main)
       when is_binary(head) and is_binary(base) and head != base and is_binary(main) do
    match?({:ok, _}, git(root, ["merge-base", "--is-ancestor", head, main]))
  end

  defp merged?(_root, _info, _main), do: false

  defp fields(root, main) do
    case git(root, ["rev-parse", "HEAD"]) do
      {:ok, head} -> [head: head, base: main || head]
      :error -> []
    end
  end

  defp remote_main(root, remote) do
    with {:ok, _} <- git(root, ["fetch", "-q", "--no-tags", remote, "refs/heads/main"]),
         {:ok, sha} <- git(root, ["rev-parse", "FETCH_HEAD"]) do
      sha
    else
      _ -> nil
    end
  end

  defp approved?(path) do
    with {:ok, text} <- File.read(path),
         {:ok, metadata} <- Metadata.parse(text) do
      Metadata.text(metadata, "status") in ["approved", "in-progress"]
    else
      _ -> false
    end
  end

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      _ -> :error
    end
  end
end
