defmodule Lagrange.Loop do
  @moduledoc """
  Runs a product's OpenSpec change through a coding loop
  (`coding-loop/FR-001` to `coding-loop/FR-053`): `mix lagrange.loop`.
  """
  @moduledoc tier: :public
  use Boundary,
    exports: [Config],
    dirty_xrefs: [
      Gatehouse.Actor,
      Gatehouse.Base,
      Gatehouse.Budget.Schedulers,
      Gatehouse.Disk,
      Gatehouse.Environment,
      Gatehouse.Glob,
      Gatehouse.HeavyRun,
      Gatehouse.HeavyRun.Queue,
      Gatehouse.HeavyRun.Queue.Tickets,
      Gatehouse.HeavyRun.Records,
      Gatehouse.HeavyRun.Remote,
      Gatehouse.HeavyRun.Route,
      Gatehouse.HeavyRun.Seat,
      Gatehouse.Hosts,
      Gatehouse.OpenSpec.Chains,
      Gatehouse.OpenSpec.Contract,
      Gatehouse.OpenSpec.Escalation,
      Gatehouse.OpenSpec.Land,
      Gatehouse.OpenSpec.Land.Lock,
      Gatehouse.OpenSpec.Land.Store,
      Gatehouse.OpenSpec.LaneNew,
      Gatehouse.OpenSpec.Metadata,
      Gatehouse.OpenSpec.Metrics.Landed,
      Gatehouse.OpenSpec.Ready,
      Gatehouse.OpenSpec.Roadmap,
      Gatehouse.OpenSpec.Schemas,
      Gatehouse.OpenSpec.TaskCommit,
      Gatehouse.OpenSpec.WorktreeReady,
      Gatehouse.Store,
      Gatehouse.Tests.Flake,
      Gatehouse.WorktreeRemoval
    ]
end
