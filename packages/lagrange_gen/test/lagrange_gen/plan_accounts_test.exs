# protects: platform/FR-238 - gen.plan wires the accounts again from the plan it applies
defmodule LagrangeGen.PlanAccountsTest do
  use ExUnit.Case, async: true

  alias LagrangeGen.{Accounts, Plan}

  @base %{
    "mix.exs" => """
    defmodule Test.MixProject do
      use Mix.Project

      def project, do: [app: :test, version: "0.1.0", deps: deps()]

      defp deps do
        [
          {:ash_phoenix, "~> 2.3"},
          {:ash_postgres, "~> 2.6"}
        ]
      end
    end
    """,
    ".formatter.exs" => "[import_deps: [:phoenix, :ash, :ash_postgres]]\n",
    "config/config.exs" => "import Config\n\nconfig :test, ash_domains: [Test.Content]\n",
    "config/test.exs" => "import Config\n",
    "lib/test/application.ex" =>
      "    children = [\n      Test.Repo,\n      TestWeb.Endpoint\n    ]\n",
    "lib/test/repo.ex" => "defmodule Test.Repo do\nend\n",
    "lib/test/content/task.ex" => "defmodule Test.Content.Task do\nend\n",
    "lib/test_web.ex" =>
      "  def live_view do\n    quote do\n      use Phoenix.LiveView\n    end\n  end\n",
    "lib/test_web/router.ex" => """
    defmodule TestWeb.Router do
      pipeline :browser do
        plug :frame_headers
        plug :visitor
      end

      scope "/", TestWeb do
        pipe_through :browser
        live "/", HomeLive
      end

      defp visitor(conn, _opts) do
        conn
      end
    end
    """,
    "AGENTS.md" => "# test\n\n## Adding an entity\n",
    "lib/test_web/components/layouts/app.html.heex" => "{@inner_content}\n",
    "priv/repo/seeds/design.exs" =>
      "\n_task_seeds =\n  case Ash.read!(Test.Content.Task) do\n    [] -> :seed\n  end\n\n:done\n"
  }

  defp plan(scope) do
    entity = %{"name" => "Task", "scope" => scope, "fields" => []}
    entity = if scope == "visitor", do: Map.put(entity, "follows", "account"), else: entity

    Plan.new(%{"items" => ["accounts", "organizations"], "entities" => [entity]})
  end

  # The application of S1: accounts wired while `Task` follows the account.
  defp app do
    files = Accounts.wire(@base, "test", plan("visitor"))
    assert files["lib/test/accounts/claim.ex"] =~ "Test.Content.Task"
    assert files["priv/repo/seeds/design.exs"] =~ "Test.Content.Task"
    Map.put(files, Plan.path(), Plan.encode(plan("visitor")))
  end

  defp apply_plan(files, plan, dir) do
    path = Path.join(dir, "plan.json")
    File.write!(path, Plan.encode(plan))

    Igniter.Test.test_project(files: files)
    |> Igniter.compose_task(Mix.Tasks.LagrangeGen.Gen.Plan, [path])
  end

  defp changed(igniter) do
    for source <- Rewrite.sources(igniter.rewrite),
        Rewrite.Source.updated?(source),
        do: Rewrite.Source.get(source, :path)
  end

  defp content(igniter, path) do
    {:ok, source} = Rewrite.source(igniter.rewrite, path)
    Rewrite.Source.get(source, :content)
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "platform/FR-238/S1"
  test "platform/FR-238/S1 an entity moved to its organization is neither seeded nor claimed",
       %{tmp_dir: dir} do
    igniter = apply_plan(app(), plan("organization"), dir)

    refute content(igniter, "lib/test/accounts/claim.ex") =~ "Task"
    refute content(igniter, "priv/repo/seeds/design.exs") =~ "Test.Content.Task"
    assert "lib/test/accounts/claim.ex" in changed(igniter)
    assert "priv/repo/seeds/design.exs" in changed(igniter)
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "platform/FR-238/S2"
  test "platform/FR-238/S2 an unchanged plan changes no account file", %{tmp_dir: dir} do
    igniter = apply_plan(app(), plan("visitor"), dir)

    assert Enum.filter(changed(igniter), &String.starts_with?(&1, "lib/test/accounts/")) == []
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "platform/FR-237/S3"
  test "platform/FR-237/S3 gen.plan names an edited claim it keeps", %{tmp_dir: dir} do
    files =
      Map.update!(
        app(),
        "lib/test/accounts/claim.ex",
        &String.replace(&1, "@moduledoc", "# Ours.\n  @moduledoc")
      )

    igniter = apply_plan(files, plan("organization"), dir)

    assert content(igniter, "lib/test/accounts/claim.ex") == files["lib/test/accounts/claim.ex"]

    assert Enum.any?(
             igniter.notices,
             &(&1 =~ "lib/test/accounts/claim.ex was edited" and &1 =~ "follow the account: none")
           )
  end
end
