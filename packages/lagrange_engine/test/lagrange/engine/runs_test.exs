defmodule Lagrange.Engine.RunsTest do
  @moduledoc "The public entry points return what the internal calls they replace return."
  use Lagrange.Engine.Test.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Engine.Workers.RunReconcileWorker

  @tag subject: "Lagrange.Engine.Runs.reconcile/1/enqueues-the-reconcile-job"
  test "reconcile/1 enqueues the reconcile job" do
    assert {:ok, %Oban.Job{worker: worker}} = Lagrange.Engine.Runs.reconcile()
    assert worker == inspect(RunReconcileWorker)
    assert_enqueued(worker: RunReconcileWorker)
  end

  @tag subject: "Lagrange.Platform.Release.template_files/0/lists-the-template-files"
  test "template_files/0 lists the template module's own source, and each file it lists exists" do
    files = Lagrange.Platform.Release.template_files()

    assert Enum.any?(files, &String.ends_with?(&1, "lib/lagrange/platform_release_template.ex"))
    assert Enum.all?(files, &File.regular?/1)
  end
end
