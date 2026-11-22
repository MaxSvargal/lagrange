defmodule Lagrange.Loop.Test.StewardCase do
  @moduledoc """
  Fixtures of the steward tests: a fixture repository named `product`
  with a lane branch, a policy file, the verdict stream, the decision log
  and one pass through `Lagrange.Loop.Test.StewardFake`.
  """

  import Lagrange.Loop.Case

  alias Lagrange.Loop.{Steward, Verdicts}

  @doc "The context of a steward test under `dir`: `root`, `stream`, `policy`, `log`, `state`."
  def steward_setup(dir) do
    root = repo!(dir, %{})
    git!(root, ["checkout", "-q", "-b", "lane/a"])
    write!(root, "lib/a.ex", "defmodule A do\nend\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "lane a"])
    git!(root, ["checkout", "-q", "main"])

    %{
      root: root,
      stream: Path.join(dir, "verdicts/stream.jsonl"),
      policy: Path.join(dir, "steward.exs"),
      log: Path.join(dir, "steward/decisions.tsv"),
      state: Path.join(dir, "steward/state.json")
    }
  end

  @doc "Writes the policy of `allow` entries and `caps` at `ctx.policy`."
  def policy!(ctx, allow, caps \\ []) do
    File.write!(ctx.policy, inspect([caps: caps, allow: allow], pretty: true, limit: :infinity))
    ctx
  end

  @doc "Appends a stream row of repository `product` with `fields`; its id."
  def row!(ctx, fields) do
    row = Map.merge(%{"repo" => "product"}, fields)
    :ok = Verdicts.append(ctx.stream, row)
    row["id"]
  end

  @doc "A green prepush row of the batch `branches`."
  def green_batch!(ctx, id, branches) do
    row!(ctx, %{
      "row" => "verdict",
      "id" => id,
      "gate" => "prepush",
      "status" => "green",
      "commit" => String.duplicate("a", 40),
      "branches" => Enum.join(branches, ",")
    })
  end

  @doc "The steward's ledger decisions of `ctx.root` as maps of their data, oldest first."
  def log_rows(ctx) do
    for entry <- Lagrange.Loop.Orchestrator.list(ctx.root, kind: "decision"),
        entry.data["actor"] == "steward",
        do: entry.data
  end

  @doc "One steward pass over `ctx` with the fake actions, replying `replies`."
  def pass(ctx, extra \\ []) do
    Steward.pass(
      [
        root: ctx.root,
        stream: ctx.stream,
        policy: ctx.policy,
        log: ctx.log,
        state: ctx.state,
        actions: Lagrange.Loop.Test.StewardFake,
        test: self()
      ] ++ extra
    )
  end
end
