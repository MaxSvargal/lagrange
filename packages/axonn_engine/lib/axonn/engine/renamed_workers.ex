defmodule Axonn.Agents.Experiments.GuardrailWorker do
  @moduledoc false
  use Oban.Worker, queue: :experiments, max_attempts: 1

  defdelegate perform(job), to: Axonn.Engine.Evals.Experiments.GuardrailWorker
end

defmodule Axonn.Agents.Replays.ReplayWorker do
  @moduledoc false
  use Oban.Worker, queue: :experiments, max_attempts: 5

  defdelegate perform(job), to: Axonn.Engine.Evals.Replays.ReplayWorker
end

defmodule Axonn.Agents.Workers.CompactRunHistoryWorker do
  @moduledoc false
  use Oban.Worker, queue: :stages, max_attempts: 3

  defdelegate perform(job), to: Axonn.Engine.Workers.CompactRunHistoryWorker
end

defmodule Axonn.Agents.Workers.RawCaptureSweepWorker do
  @moduledoc false
  use Oban.Worker, queue: :stages, max_attempts: 3

  defdelegate perform(job), to: Axonn.Engine.Workers.RawCaptureSweepWorker
end

defmodule Axonn.Agents.Workers.RestoreWorker do
  @moduledoc false
  use Oban.Worker, queue: :stages, max_attempts: 3

  defdelegate perform(job), to: Axonn.Engine.Workers.RestoreWorker
end

defmodule Axonn.Agents.Workers.RunReconcileWorker do
  @moduledoc false
  use Oban.Worker, queue: :run_reconcile, max_attempts: 3

  defdelegate perform(job), to: Axonn.Engine.Workers.RunReconcileWorker
end

defmodule Axonn.Agents.Workers.RunStageWorker do
  @moduledoc false
  use Oban.Worker, queue: :stages, max_attempts: 3

  defdelegate perform(job), to: Axonn.Engine.Workers.StageWorker
end

defmodule Axonn.Agents.Workers.SendHeldBriefNowWorker do
  @moduledoc false
  use Oban.Worker, queue: :stages, max_attempts: 5

  defdelegate perform(job), to: Axonn.Engine.Workers.SendHeldBriefNowWorker
end

defmodule Axonn.Agents.Workers.SettleStageWorker do
  @moduledoc false
  use Oban.Worker, queue: :stages, max_attempts: 3

  defdelegate perform(job), to: Axonn.Engine.Workers.SettleStageWorker
end

defmodule Axonn.Agents.Workers.StartHeldBriefWorker do
  @moduledoc false
  use Oban.Worker, queue: :stages, max_attempts: 3

  defdelegate perform(job), to: Axonn.Engine.Workers.StartHeldBriefWorker
end
