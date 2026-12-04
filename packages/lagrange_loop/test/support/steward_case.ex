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

  @doc """
  Two steward checkouts side by side under `dir`, `alpha` (with the lane
  branch `lane/a`) and `beta`, each a repository of its own, `beta`'s with the
  `.gatehouse.exs` `loop:` section `config` and `files`, `alpha`'s with the
  pair `{home, home_files}`; the context of a run
  from `alpha`: `dir`, `root`, `beta`, `checkouts`, `stream`, `policy`, `log`, `state`.
  """
  def repos_setup(dir, config \\ "[]", files \\ %{}, {home, home_files} \\ {"[]", %{}}) do
    checkouts = Path.join(dir, "steward")
    alpha = checkout!(dir, checkouts, "alpha", home, home_files)
    beta = checkout!(dir, checkouts, "beta", config, files)
    git!(alpha, ["branch", "lane/a"])

    %{
      dir: dir,
      root: alpha,
      beta: beta,
      checkouts: checkouts,
      stream: Path.join(dir, "verdicts/stream.jsonl"),
      policy: Path.join(dir, "steward.exs"),
      log: Path.join(dir, "decisions/decisions.tsv"),
      state: Path.join(dir, "decisions/state.json")
    }
  end

  @doc "A repository `name` of its own under `checkouts`, made by `repo!/3`."
  def checkout!(dir, checkouts, name, config, files) do
    made = repo!(Path.join(dir, "made-" <> name), %{}, config: config, files: files)
    root = Path.join(checkouts, name)
    File.mkdir_p!(checkouts)
    File.rename!(made, root)
    root
  end

  @doc "A green host `prepush` row of `repo` at `commit`, with `fields`; its id."
  def green_row!(ctx, repo, id, commit, fields \\ %{}) do
    row!(
      ctx,
      Map.merge(
        %{
          "row" => "verdict",
          "id" => id,
          "repo" => repo,
          "gate" => "prepush",
          "status" => "green",
          "commit" => commit
        },
        fields
      )
    )
  end

  @doc "One steward run over `ctx` with the fake actions unless `extra` names others."
  def steward_run(ctx, extra \\ []) do
    Steward.run(
      Keyword.merge(
        [
          root: ctx.root,
          stream: ctx.stream,
          policy: ctx.policy,
          log: ctx.log,
          state: ctx.state,
          actions: Lagrange.Loop.Test.StewardFake,
          test: self()
        ],
        extra
      )
    )
  end

  @doc """
  The steward's ledger decisions as maps of their data, oldest first: of
  `ctx.root`, or, given the decision view's path, of every repository.
  """
  def log_rows(path) when is_binary(path), do: steward_decisions(nil)
  def log_rows(ctx), do: steward_decisions(ctx.root)

  defp steward_decisions(root) do
    for entry <- Lagrange.Loop.Orchestrator.list(root, kind: "decision"),
        entry.data["actor"] == "steward",
        do: entry.data
  end

  @doc "One steward pass over `ctx` with the fake actions, replying `replies`."
  def pass(ctx, extra \\ []) do
    Steward.pass(
      Keyword.merge(
        [
          root: ctx.root,
          stream: ctx.stream,
          policy: ctx.policy,
          log: ctx.log,
          state: ctx.state,
          actions: Lagrange.Loop.Test.StewardFake,
          test: self()
        ],
        extra
      )
    )
  end
end
