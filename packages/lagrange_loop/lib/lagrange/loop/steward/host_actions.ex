defmodule Lagrange.Loop.Steward.HostActions do
  @moduledoc """
  The loop host's verbs behind `Lagrange.Loop.Steward.Actions`
  (`coding-loop/FR-365`): `mix lagrange.land --batch` for a land, the
  reactor's heavy-run queue for a rerun (`coding-loop/FR-355`),
  `Lagrange.Loop.Staging.from_verdict/3` for a staging deploy
  (`coding-loop/FR-361`), `Gatehouse.OpenSpec.Approve` with the trailer
  `Acted-By: steward` for an approval, and `mix lagrange.loop answer` for an
  answer. A model choice and a converge are not on the host yet: each
  returns an error, which the steward escalates.
  """
  @moduledoc tier: :internal

  @behaviour Lagrange.Loop.Steward.Actions

  alias Lagrange.Loop.{Staging, VerdictReact}

  @impl true
  def land(trigger, ctx) do
    case branches(trigger) do
      [] ->
        {:error, "the row names no branches to land"}

      [first | _] = branches ->
        batch = trigger["batch"] || Path.basename(first)
        mix(ctx.root, ["lagrange.land" | branches] ++ ["--batch", batch, "--push"])
    end
  end

  @impl true
  def rerun(trigger, _ctx) do
    request = %{
      repo: trigger["repo"],
      commit: trigger["commit"],
      gate: trigger["gate"],
      steps: if(trigger["row"] == "classified", do: trigger["failed"]),
      rerun_of: trigger["of"] || trigger["id"]
    }

    with :ok <- VerdictReact.enqueue(request),
         do:
           {:ok,
            %{command: "queue #{request.gate} #{request.commit}", result: "queued the rerun"}}
  end

  @impl true
  def deploy(trigger, ctx) do
    command = "Lagrange.Loop.Staging.from_verdict #{trigger["commit"]}"

    case Staging.from_verdict(ctx.root, trigger) do
      {:deployed, %{commit: commit}} -> {:ok, %{command: command, result: "deployed #{commit}"}}
      :off -> {:error, "staging deploys are off for this repository"}
      {:waiting, reason} -> {:error, reason}
      {:failed, %{step: step}} -> {:error, "the deploy failed at #{step}"}
    end
  end

  @impl true
  def approve(trigger, ctx) do
    change = trigger["change"]
    command = "Gatehouse.OpenSpec.Approve.approve #{change} (Acted-By: steward)"

    case Gatehouse.OpenSpec.Approve.approve(ctx.root, [change],
           by: :orchestrator,
           commit: true,
           trailers: [{"Acted-By", "steward"}]
         ) do
      {:ok, %{approved: [^change], commit: sha}} ->
        {:ok, %{command: command, result: "approved in #{sha}"}}

      {:ok, %{refused: refused}} ->
        {:error, "refused: #{Enum.map_join(refused, "; ", fn {_, why} -> why end)}"}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @impl true
  def answer(trigger, text, ctx),
    do: mix(ctx.root, ["lagrange.loop", "answer", trigger["run"], text, "--by", "orchestrator"])

  @impl true
  def choose(_trigger, _options, _ctx),
    do: {:error, "no model runner for the steward on this host"}

  @impl true
  def converge_check(_trigger, _ctx),
    do: {:error, "mix host.converge --check names no changed roles yet"}

  @impl true
  def converge(_trigger, _ctx),
    do: {:error, "mix host.converge --check names no changed roles yet"}

  defp branches(trigger) do
    case trigger["branches"] do
      list when is_list(list) -> list
      text when is_binary(text) -> String.split(text, ",", trim: true)
      _ -> []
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
