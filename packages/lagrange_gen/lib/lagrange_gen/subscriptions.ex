defmodule LagrangeGen.Subscriptions do
  @moduledoc """
  Plans people subscribe to: the billing domain, its pages and the edits that wire
  them into an application with accounts and payments. Applying it again
  changes nothing.
  """

  alias LagrangeGen.{Backend, Plan, Template}
  alias LagrangeGen.Subscriptions.WebSources

  defp template(path, flags \\ []), do: Template.read(:lagrange_gen, path, flags)

  # ⚠️ An application holding its plan under the old name compiles against that file.
  defp plans(files) do
    if Map.has_key?(files, Plan.path()) or not Map.has_key?(files, Plan.old_path()),
      do: template("subscriptions/plans.ex"),
      else: String.replace(template("subscriptions/plans.ex"), Plan.path(), Plan.old_path())
  end

  @doc "`files`, as `path => contents`, with subscriptions added for `plan`."
  @spec wire(%{Path.t() => String.t()}, String.t(), Plan.t()) :: %{Path.t() => String.t()}
  def wire(files, app, %Plan{} = plan) do
    organizations? = Plan.organizations?(plan)
    spell = &LagrangeGen.Accounts.spell(&1, app)

    files
    |> Map.merge(new_files(files, app, organizations?, spell), fn _path, kept, _new -> kept end)
    |> Backend.wire(Enum.map(edits(app), &LagrangeGen.Accounts.spelled(&1, spell)))
    |> Backend.wire(found_edits(files, app, spell))
  end

  defp new_files(files, app, organizations?, spell) do
    lib = "lib/#{app}"
    web = "lib/#{app}_web"
    billing = "#{lib}/billing"

    %{
      "#{lib}/billing.ex" => template("subscriptions/domain.ex"),
      "#{billing}/plans.ex" => plans(files),
      "#{billing}/entitlements.ex" => template("subscriptions/entitlements.ex"),
      "#{billing}/subscriptions.ex" =>
        template("subscriptions/subscriptions.ex", organizations?: organizations?),
      "#{billing}/subscription.ex" => template("subscriptions/subscription.ex"),
      "#{billing}/renew.ex" => template("subscriptions/renew.ex"),
      "#{billing}/jobs.ex" => template("subscriptions/jobs.ex"),
      "#{billing}/charge.ex" => template("subscriptions/charge.ex"),
      "#{billing}/payment_method.ex" => template("subscriptions/payment_method.ex"),
      "#{billing}/notice.ex" => template("subscriptions/notice.ex"),
      "#{billing}/checks/subscriber.ex" => template("subscriptions/subscriber_check.ex"),
      "#{web}/controllers/pricing_controller.ex" =>
        template("subscriptions/web/pricing_controller.ex"),
      "#{web}/controllers/pricing_html.ex" => template("subscriptions/web/pricing_html.ex"),
      "#{web}/controllers/billing_controller.ex" =>
        template("subscriptions/web/billing_controller.ex"),
      "#{web}/controllers/billing_html.ex" => template("subscriptions/web/billing_html.ex"),
      "#{web}/controllers/fake_clock_controller.ex" =>
        template("subscriptions/web/clock_controller.ex"),
      "#{web}/controllers/fake_clock_html.ex" => template("subscriptions/web/clock_html.ex"),
      "#{web}/controllers/export_controller.ex" =>
        template("subscriptions/web/export_controller.ex"),
      "#{web}/controllers/subscribers_controller.ex" =>
        template("subscriptions/web/subscribers_controller.ex"),
      "#{web}/controllers/subscribers_html.ex" =>
        template("subscriptions/web/subscribers_html.ex"),
      "#{web}/components/billing_notice.ex" => template("subscriptions/web/notice_component.ex"),
      "priv/repo/migrations/20000101000000_add_oban_jobs.exs" =>
        template("subscriptions/oban_migration.exs"),
      "test/#{app}/billing/subscriber_isolation_test.exs" =>
        template("subscriptions/isolation_test.exs", organizations?: organizations?),
      "test/#{app}_web/subscribers_test.exs" =>
        template("subscriptions/web/subscribers_test.exs"),
      "test/support/entitled.ex" => template("subscriptions/entitled.ex")
    }
    |> Map.new(fn {path, source} -> {path, spell.(source)} end)
  end

  defp edits(app) do
    web = "lib/#{app}_web"
    router = "#{web}/router.ex"

    [
      {:insert, ".formatter.exs", ":ash_oban", ":ash_postgres",
       ":ash_postgres, :ash_oban, :ash_state_machine"},
      {:insert, "config/config.exs", "MyApp.Billing", ~r/ash_domains: \[[^\]]*\]/,
       &String.replace_suffix(&1, "]", ", MyApp.Billing]")},
      {:insert, "config/config.exs", "config :my_app, Oban",
       ~S|import_config "#{config_env()}.exs"|,
       """
       config :my_app, Oban,
         repo: MyApp.Repo,
         queues: [billing: 5],
         plugins: [{Oban.Plugins.Cron, []}]

       import_config "\#{config_env()}.exs"\
       """},
      {:append, "config/test.exs", "config :my_app, Oban",
       "\nconfig :my_app, Oban, testing: :manual\n\nconfig :my_app, MyApp.Billing.Jobs, after_migrations: true\n"},
      {:insert, "lib/my_app/application.ex", "MyApp.Billing.Jobs", "MyApp.Repo,\n",
       "MyApp.Repo,\n      MyApp.Billing.Jobs,\n"},
      {:insert, "test/test_helper.exs", "MyApp.Billing.Jobs.start",
       ~r/^LagrangeTestKit\.start\(\n/m,
       &(&1 <> "  after: fn -> {:ok, _jobs} = MyApp.Billing.Jobs.start() end,\n")},
      {:insert, router, "BillingController", ~s(get "/sign-out", AuthController, :sign_out),
       ~s(get "/sign-out", AuthController, :sign_out) <> WebSources.routes()},
      {:insert, router, "FakeClockController",
       ~s(    get "/payments/fake/:ref", FakePaymentController, :show\n),
       ~s(    get "/payments/fake/clock", FakeClockController, :show\n) <>
         ~s(    post "/payments/fake/clock", FakeClockController, :create\n) <>
         ~s(    get "/payments/fake/:ref", FakePaymentController, :show\n)},
      {:insert, router, "SubscribersController", ~s(    get "/", OwnerController, :index\n),
       ~s(    get "/", OwnerController, :index\n    get "/subscribers", SubscribersController, :index\n)},
      {:insert, "#{web}/components/layouts/app.html.heex", "BillingNotice", "{@inner_content}",
       "<MyAppWeb.BillingNotice.banner who={assigns[:who]} />\n{@inner_content}"},
      {:append, "AGENTS.md", "\n## Subscriptions\n", WebSources.guide()}
    ]
  end

  defp found_edits(files, app, spell) do
    [
      {spell.("defmodule MyAppWeb.OwnerHTML"), "/owner/subscribers",
       "<ul class=\"owner-pages\">\n",
       "<ul class=\"owner-pages\">\n    <li><a href=\"/owner/subscribers\">Subscriptions</a></li>\n"},
      {spell.("defmodule MyAppWeb.PaymentNotificationController"), "Billing.Subscriptions.notify",
       "{status, _outcome} = Payments.notify(provider, conn)",
       spell.("""
       {status, _outcome} =
             case Payments.notify(provider, conn) do
               {200, :ignored} -> MyApp.Billing.Subscriptions.notify(provider, conn)
               answer -> answer
             end\
       """)}
    ]
    |> Enum.flat_map(fn {module, present, pattern, replacement} ->
      for {path, source} <- files,
          String.starts_with?(path, "lib/#{app}_web/"),
          String.contains?(source, module <> " do"),
          do: {:insert, path, present, pattern, replacement}
    end)
  end
end
