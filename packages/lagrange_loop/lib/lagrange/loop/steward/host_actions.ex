defmodule Lagrange.Loop.Steward.HostActions do
  @moduledoc """
  The loop host's verbs behind `Lagrange.Loop.Steward.Actions`
  (`coding-loop/FR-365`): `mix lagrange.land --batch` for a land unless a red
  main holds landings (`Lagrange.Loop.Land.held/2`), the
  reactor's heavy-run queue for a rerun (`coding-loop/FR-355`),
  `Lagrange.Loop.Staging.from_verdict/3` for a staging deploy
  (`coding-loop/FR-361`), `Gatehouse.OpenSpec.Approve` with the trailer
  `Acted-By: steward` for an approval, and `Lagrange.Loop.Decide` in the
  ask's own repository (the row's `root`) for an answer, and for a close
  with the run withdrawn (`coding-loop/FR-1656`), or of an inbox item row
  by closing the item (`coding-loop/FR-2262`). A model choice and a converge are not on the host yet: each
  returns an error, which the steward escalates. `command/3` is the text
  each verb runs, which a shadow pass names (`coding-loop/FR-497`).
  """
  @moduledoc tier: :internal

  @behaviour Lagrange.Loop.Steward.Actions

  alias Lagrange.Loop.{Decide, Inbox, Land, Staging, VerdictReact}
  alias Lagrange.Loop.Steward.{Authorship, Repository}

  @no_runner "no model runner for the steward on this host"

  @impl true
  def land(trigger, ctx) do
    case {mix_args(:land, trigger), Land.held(ctx.root, trigger["hotfix"])} do
      {nil, _} -> {:error, "the row names no branches to land"}
      {_, {:error, :hold, detail}} -> {:error, detail}
      {args, :ok} -> mix(ctx.root, args)
    end
  end

  @impl true
  def rerun(trigger, ctx) do
    request = %{
      repo: trigger["repo"],
      commit: trigger["commit"],
      gate: trigger["gate"],
      steps: if(trigger["row"] == "classified", do: trigger["failed"]),
      rerun_of: trigger["of"] || trigger["id"]
    }

    with :ok <- VerdictReact.enqueue(request),
         do: {:ok, %{command: command(:rerun, trigger, ctx), result: "queued the rerun"}}
  end

  @impl true
  def deploy(trigger, ctx) do
    command = command(:deploy, trigger, ctx)

    case Staging.from_verdict(ctx.root, trigger, base: Repository.main(ctx.root)) do
      {:deployed, %{commit: commit}} -> {:ok, %{command: command, result: "deployed #{commit}"}}
      :off -> {:error, "staging deploys are off for this repository"}
      {:waiting, reason} -> {:error, reason}
      {:failed, %{step: step}} -> {:error, "the deploy failed at #{step}"}
    end
  end

  @impl true
  def approve(trigger, ctx) do
    change = trigger["change"]
    command = command(:approve, trigger, ctx)

    case Gatehouse.OpenSpec.Approve.approve(ctx.root, [change],
           by: :orchestrator,
           commit: true,
           trailers: [{"Acted-By", "steward"} | rule_trailer(trigger)]
         ) do
      {:ok, %{approved: [^change], commit: sha}} ->
        {:ok, %{command: command, result: "approved in #{sha}"}}

      {:ok, %{refused: refused}} ->
        {:error, "refused: #{Enum.map_join(refused, "; ", fn {_, why} -> why end)}"}

      {:error, reason} ->
        {:error, reason}
    end
  end

  # coding-loop/FR-594: a draft row is approved under the fixed rule.
  defp rule_trailer(%{"row" => "draft"}), do: [{"Approval-Rule", "tooling-draft"}]
  defp rule_trailer(_trigger), do: []

  @impl true
  def answer(trigger, text, ctx) do
    command = command({:answer, text}, trigger, ctx)

    case decide(trigger, ctx, text, []) do
      {:ok, :decided, _} -> {:ok, %{command: command, result: "answer recorded"}}
      {:ok, :already_applied} -> {:ok, %{command: command, result: "already applied"}}
      {:error, reason} -> {:error, reason}
    end
  end

  @impl true
  def close(%{"row" => "item"} = trigger, reason, ctx) do
    case Ash.get(Lagrange.Loop.Store.Item, trigger["item"]) do
      {:ok, %{closed_at: nil} = item} ->
        Inbox.close_item(item, reason)
        {:ok, %{command: command({:close, reason}, trigger, ctx), result: "closed"}}

      {:ok, _closed} ->
        {:ok, %{command: command({:close, reason}, trigger, ctx), result: "already applied"}}

      {:error, error} ->
        {:error, Exception.message(error)}
    end
  end

  def close(trigger, reason, ctx) do
    root = run_root(trigger, ctx)

    effect = fn {:run, run, _item}, _answer ->
      Inbox.withdraw_run(root, run, reason)
      :ok
    end

    case decide(trigger, ctx, "close: " <> reason, effect: effect) do
      {:ok, :decided, _} ->
        {:ok, %{command: command({:close, reason}, trigger, ctx), result: "closed"}}

      {:ok, :already_applied} ->
        {:ok, %{command: command({:close, reason}, trigger, ctx), result: "already applied"}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp decide(trigger, ctx, text, opts) do
    opts = [by: :orchestrator, person: "steward", surface: "steward", session: nil] ++ opts
    Decide.decide(run_root(trigger, ctx), {:run, trigger["run"]}, text, opts)
  end

  # The repository the run belongs to: the ask row's `root`, else the checkout.
  defp run_root(trigger, ctx), do: trigger["root"] || ctx.root

  @impl true
  def choose(_trigger, _options, _ctx), do: {:error, @no_runner}

  @impl true
  def lacks(_opts), do: %{choose: @no_runner}

  @impl true
  def converge_check(_trigger, _ctx),
    do: {:error, "mix host.converge --check names no changed roles yet"}

  @impl true
  def converge(_trigger, _ctx),
    do: {:error, "mix host.converge --check names no changed roles yet"}

  @impl true
  def command(:rerun, trigger, _ctx), do: "queue #{trigger["gate"]} #{trigger["commit"]}"

  def command(:deploy, trigger, _ctx),
    do: "Lagrange.Loop.Staging.from_verdict #{trigger["commit"]}"

  def command(:approve, trigger, _ctx),
    do: "Gatehouse.OpenSpec.Approve.approve #{trigger["change"]} (Acted-By: steward)"

  def command(:converge, _trigger, _ctx), do: "mix host.converge"

  def command({:answer, text}, trigger, _ctx),
    do: "Lagrange.Loop.Decide.decide #{trigger["run"]} #{inspect(text)}"

  def command({:close, reason}, %{"row" => "item"} = trigger, _ctx),
    do: "Lagrange.Loop.Inbox.close_item #{trigger["key"]} (#{reason})"

  def command({:close, reason}, trigger, _ctx),
    do: "Lagrange.Loop.Decide.decide #{trigger["run"]} (close, withdraw: #{reason})"

  def command(verb, trigger, _ctx) do
    case mix_args(verb, trigger) do
      nil -> "none: the row names no branches to land"
      args -> Enum.join(["mix" | args], " ")
    end
  end

  defp mix_args(:land, trigger) do
    case Authorship.branches(trigger) do
      [] ->
        nil

      [first | _] = branches ->
        ["lagrange.land" | branches] ++
          ["--batch", trigger["batch"] || Path.basename(first), "--push"]
    end
  end

  defp mix(root, args) do
    command = Enum.join(["mix" | args], " ")

    case System.cmd("mix", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, %{command: command, result: last_line(out)}}
      {out, status} -> {:error, "#{command} exited #{status}: #{last_line(out)}"}
    end
  rescue
    error -> {:error, Exception.message(error)}
  end

  defp last_line(out),
    do:
      out
      |> String.split("\n", trim: true)
      |> List.last()
      |> Kernel.||("")
      |> String.slice(0, 300)
end
