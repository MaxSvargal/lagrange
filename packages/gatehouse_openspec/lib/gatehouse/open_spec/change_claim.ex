defmodule Gatehouse.OpenSpec.ChangeClaim do
  @moduledoc """
  Refreshes the claim on a change, `refs/claims/<change>` on the claims
  remote, that the branch checked out at a checkout holds
  (`coding-loop/FR-344`, `coding-loop/FR-611`): the ref is replaced under its
  lease with the same holder and checkout, the time now, the branch's
  commit as `head` and the claim's `base` kept.
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.IdClaims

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

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      _ -> :error
    end
  end
end
