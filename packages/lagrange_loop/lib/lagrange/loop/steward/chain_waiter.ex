defmodule Lagrange.Loop.Steward.ChainWaiter do
  @moduledoc """
  One verdict waiter per chain of batches (`coding-loop/FR-439`, design
  D10). A chain is the batches one landing order sends one after another
  on one repository, named by its first batch. `open/3` creates its waiter
  with the planned batches, or returns the open one; `join/3` adds a later
  batch; the waiter ends when every batch of the chain is green.

  The waiter decides by rule alone and starts no model turn: `feed/1` reads
  the stream rows it has not seen and

  - a red or lost verdict of a batch that the rule table handles is noted,
    and wakes no one; one it does not handle wakes the orchestrator at once,
    naming the batch and the failed steps, and the waiter stays open;
  - an ask of the repository goes to one steward pass
    (`Lagrange.Loop.Steward.pass/1`): answered by a policy entry, it wakes
    no one and its decision-log row is the record; otherwise it wakes;
  - a green verdict of a batch that is not the last green one is noted; the
    last wakes once and ends the waiter.

  The rule table is `act-on-every-red-verdict-at-once`'s, passed as
  `:rules` (a function of the row: `{:handled, rule}` or `:unhandled`).
  Until that change lands the default table handles nothing, so every red
  wakes: an escalation, not a call.

  Each waiter is one JSON file under the waiters directory (default: the
  stream's directory's `waiters`), keyed by the chain.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Steward, VerdictReact, Verdicts}

  @type wake :: %{chain: String.t(), kind: String.t(), batch: String.t() | nil, text: String.t()}

  @doc "The waiter of the chain whose first batch is `batches`'s first, created if none is; the chain."
  @spec open(Path.t(), String.t(), [String.t()]) :: String.t()
  def open(dir, repo, [chain | _] = batches) do
    case read(dir, chain) do
      nil ->
        save!(dir, %{
          "chain" => chain,
          "repo" => repo,
          "batches" => batches,
          "green" => [],
          "seen" => [],
          "notes" => [],
          "ended" => false
        })

      _waiter ->
        :ok
    end

    chain
  end

  @doc "Adds `batch` to the open waiter of `chain`; `{:error, reason}` when there is none."
  @spec join(Path.t(), String.t(), String.t()) :: :ok | {:error, String.t()}
  def join(dir, chain, batch) do
    case read(dir, chain) do
      %{"ended" => false} = w ->
        save!(dir, Map.update!(w, "batches", &Enum.uniq(&1 ++ [batch])))

      %{} ->
        {:error, "the chain #{chain} has ended"}

      nil ->
        {:error, "no waiter for the chain #{chain}"}
    end
  end

  @doc "The waiters of `dir`, ended ones included, by chain."
  @spec list(Path.t()) :: [map()]
  def list(dir) do
    dir
    |> Path.join("*.json")
    |> Path.wildcard()
    |> Enum.sort()
    |> Enum.flat_map(fn path ->
      case path |> File.read!() |> JSON.decode() do
        {:ok, %{} = w} -> [w]
        _ -> []
      end
    end)
  end

  @doc """
  One read of the stream for every open waiter; the wakes sent through
  `opts[:wake]`. Options: `:waiters`, `:stream`, `:repo`, `:rules`, `:wake`
  and `:steward` (the options of the steward pass an ask goes to).
  """
  @spec feed(keyword()) :: [wake()]
  def feed(opts) do
    stream = opts[:stream] || Verdicts.path()
    dir = opts[:waiters] || Path.join(Path.dirname(stream), "waiters")
    rows = Verdicts.read(stream)

    for %{"ended" => false} = w <- list(dir),
        opts[:repo] in [nil, w["repo"]],
        wake <- step(dir, w, rows, opts) do
      if is_function(opts[:wake], 1), do: opts[:wake].(wake)
      wake
    end
  end

  defp step(dir, waiter, rows, opts) do
    seen = MapSet.new(waiter["seen"])

    fresh =
      Enum.filter(rows, &(&1["repo"] == waiter["repo"] and not MapSet.member?(seen, &1["id"])))

    {waiter, wakes} =
      Enum.reduce(fresh, {waiter, []}, fn row, {w, wakes} ->
        w = Map.update!(w, "seen", &[row["id"] | &1])

        if w["ended"] do
          {w, wakes}
        else
          case decide(w, row, opts) do
            {:note, text, w} -> {Map.update!(w, "notes", &(&1 ++ [text])), wakes}
            {:wake, wake, w} -> {w, [wake | wakes]}
            {:quiet, w} -> {w, wakes}
          end
        end
      end)

    save!(dir, waiter)
    Enum.reverse(wakes)
  end

  defp decide(w, %{"row" => "verdict", "batch" => batch} = row, opts) when is_binary(batch) do
    cond do
      batch not in w["batches"] ->
        {:quiet, w}

      row["status"] in ["green", "ok"] ->
        w = Map.update!(w, "green", &Enum.uniq(&1 ++ [batch]))

        if Enum.all?(w["batches"], &(&1 in w["green"])) do
          text =
            "#{w["repo"]}: every batch of the chain #{w["chain"]} is green, the last #{batch}"

          {:wake, wake(w, "green", batch, text), Map.put(w, "ended", true)}
        else
          {:note, "#{batch} green; #{length(w["batches"]) - length(w["green"])} batch(es) to go",
           w}
        end

      row["status"] in ["red", "lost"] ->
        case rules(opts).(row) do
          {:handled, rule} ->
            {:note, "#{batch} #{row["status"]}; rule #{rule} acts on it", w}

          _ ->
            text =
              "#{w["repo"]}: batch #{batch} of the chain #{w["chain"]} is #{row["status"]}, " <>
                "failed #{Enum.join(List.wrap(row["failed"]), ", ")}; no rule handles it"

            {:wake, wake(w, "red", batch, text), w}
        end

      true ->
        {:quiet, w}
    end
  end

  defp decide(w, %{"row" => "ask"} = row, opts) do
    if answered?(row, opts[:steward]) do
      {:note, "the steward answered #{row["id"]} by policy", w}
    else
      text = "#{w["repo"]}: the ask #{row["id"]} is outside the policy; it waits on you"
      {:wake, wake(w, "ask", nil, text), w}
    end
  end

  defp decide(w, _row, _opts), do: {:quiet, w}

  # FR-439/S3: one steward pass; the ask is answered when an answer entry's
  # action on it is done (not escalated) in the steward's state.
  defp answered?(_row, nil), do: false

  defp answered?(row, steward) do
    Steward.pass(steward)
    state = Steward.state(steward[:state] || (steward[:stream] || Verdicts.path()) <> ".steward")

    Enum.any?(state["done"], fn {key, result} ->
      String.ends_with?(key, "|" <> row["id"]) and result != "escalated"
    end)
  end

  defp rules(opts), do: opts[:rules] || (&no_rules/1)

  @doc "The rule table until `act-on-every-red-verdict-at-once` lands: it handles nothing."
  @spec no_rules(map()) :: :unhandled
  def no_rules(_row), do: :unhandled

  defp wake(w, kind, batch, text), do: %{chain: w["chain"], kind: kind, batch: batch, text: text}

  defp read(dir, chain) do
    case File.read(file(dir, chain)) do
      {:ok, text} -> with {:ok, %{} = w} <- JSON.decode(text), do: w, else: (_ -> nil)
      {:error, _} -> nil
    end
  end

  defp save!(dir, waiter) do
    VerdictReact.save!(file(dir, waiter["chain"]), waiter)
    :ok
  end

  defp file(dir, chain),
    do: Path.join(dir, String.replace(chain, ~r/[^A-Za-z0-9._-]/, "_") <> ".json")
end
