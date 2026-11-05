defmodule MyApp.SummarizeTest do
  use MyApp.DataCase, async: true
  use Lagrange.Engine.Test

  @admin %{id: "starter-admin", platform_admin?: true}

  setup do
    :ok = bind_fakes()
    {:ok, tenant} = Lagrange.Tenancy.provision_tenant("starter", actor: @admin)
    {:ok, tenant} = Lagrange.Tenancy.activate_tenant(tenant, actor: @admin)
    {:ok, scope} = Lagrange.Scope.for_tenant(tenant, actor: @admin)

    project =
      Lagrange.Platform.Standalone.Project
      |> Ash.Changeset.for_create(:create, %{owner_ref: tenant.id, name: "starter"},
        authorize?: false
      )
      |> Ash.create!()

    %{scope: scope, project: project}
  end

  test "FR-065/S1 a run of summarize completes with the model's summary", context do
    script(:summarizer, [%{"summary" => "A short summary."}])

    report =
      run(MyApp.Summarize, "Summarize this note.",
        scope: context.scope,
        project: context.project
      )

    assert report.run.state == :completed
    assert report.stop == :ended
    assert [%{content: %{"text" => "A short summary."}}] = report.artifacts
    assert [prompt] = prompts(:summarizer)
    assert inspect(prompt) =~ "summary"
  end
end
