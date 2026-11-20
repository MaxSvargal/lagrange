defmodule Lagrange.Hosting.Web.ColdStartSnapshotBrowserTest do
  @moduledoc """
  The snapshot page `Lagrange.Hosting.Web.ColdStart` serves, in a real browser:
  it turns into the live page once the site answers, and holds a form
  submitted before then (`sandbox/FR-331`).
  """
  use Lagrange.Platform.DataCase, async: false
  @moduletag :integration_docker
  @moduletag :capture_log
  @moduletag timeout: :timer.minutes(10)

  import Plug.Test, only: [conn: 2]

  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.Routing.DomainRegistration
  alias Lagrange.Hosting.Routing.PageSnapshot
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Platform.TestSupport.Generators.Tenancy
  alias LagrangeBrowser.BrowserSandbox

  @endpoint Lagrange.Hosting.Test.Endpoint

  @home """
  <html><head><title>Bakery</title></head><body>
  <h1>Saved bakery</h1>
  <form method="post" action="/contact">
  <input type="hidden" name="_csrf_token" value="stale">
  <input name="message">
  <button type="submit">Send</button>
  </form>
  </body></html>
  """

  # The browser asks a site that exists only in `page.route`: asleep, a probe
  # gets 503 and a POST is counted as one sent to the sleeping site; awake,
  # the live page carries a fresh CSRF token.
  @script ~S"""
  const { chromium } = require("/opt/recorder/node_modules/playwright");
  const fs = require("fs");
  const snapshot = fs.readFileSync("/workspace/snapshot.html", "utf8");
  const scenario = process.argv[2];
  const live = '<html><head><meta name="csrf-token" content="fresh"></head><body><h1>Live bakery</h1></body></html>';
  const result = { scenario, asleepPosts: 0, posts: [], heading: null, banner: null };

  (async () => {
    let awake = false;
    const browser = await chromium.launch({ args: ["--disable-gpu"] });
    try {
      const page = await browser.newPage();
      await page.route("http://bakery.test/**", async (route) => {
        const request = route.request();
        if (request.method() === "POST") {
          if (awake) result.posts.push(request.postData());
          else result.asleepPosts += 1;
          return route.fulfill({ status: 200, contentType: "text/html", body: "<h1>Thanks</h1>" });
        }
        if (!awake) {
          const probe = request.headers()["x-lagrange-snapshot-probe"];
          return probe
            ? route.fulfill({ status: 503, body: "" })
            : route.fulfill({ status: 200, contentType: "text/html", body: snapshot });
        }
        return route.fulfill({ status: 200, contentType: "text/html", body: live });
      });

      await page.goto("http://bakery.test/");

      if (scenario === "swap") {
        await page.waitForTimeout(2500);
        awake = true;
        await page.waitForSelector("text=Live bakery", { timeout: 15000 });
        result.heading = await page.textContent("h1");
      } else {
        await page.fill('input[name="message"]', "two loaves");
        await page.click("button[type=submit]");
        await page.waitForTimeout(2500);
        result.banner = await page.textContent("#lagrange-snapshot");
        awake = true;
        await page.waitForSelector("text=Thanks", { timeout: 15000 });
      }
    } catch (error) {
      result.error = String(error);
    } finally {
      fs.writeFileSync("/workspace/result-" + scenario + ".json", JSON.stringify(result));
      await browser.close();
    }
  })();
  """

  setup_all do
    if BrowserSandbox.available?(), do: :ok, else: {:ok, skip: "no browser sandbox on this host"}
  end

  setup do
    ctx = %{
      stack: Mechanism.install(:healthy, stack: :recording),
      tenant: Tenancy.active_tenant()
    }

    dir = BrowserSandbox.workspace("cold-start-snapshot")
    File.write!(Path.join(dir, "snapshot.html"), served(ctx))
    File.write!(Path.join(dir, "swap.cjs"), @script)
    File.chmod!(Path.join(dir, "swap.cjs"), 0o644)

    {:ok, session} = BrowserSandbox.open(dir, owner_ref: "cold-start-snapshot-test")
    on_exit(fn -> BrowserSandbox.close(session, "cold start snapshot test") end)
    %{session: session, dir: dir}
  end

  @tag scenario: "sandbox/FR-331/S3"
  test "the page becomes live without a reload by the visitor", ctx do
    result = run(ctx, "swap")

    assert result["error"] == nil
    assert result["heading"] == "Live bakery"
  end

  @tag scenario: "sandbox/FR-331/S4"
  test "a form on the snapshot is held, not lost", ctx do
    result = run(ctx, "form")

    assert result["error"] == nil
    assert result["asleepPosts"] == 0
    assert result["banner"] =~ "Waking up"
    assert [posted] = result["posts"]
    assert URI.decode_query(posted) == %{"_csrf_token" => "fresh", "message" => "two loaves"}
  end

  defp run(%{session: session, dir: dir}, scenario) do
    assert :ok = BrowserSandbox.exec(session, {"node", ["/workspace/swap.cjs", scenario]}, 60_000)
    dir |> Path.join("result-#{scenario}.json") |> File.read!() |> Jason.decode!()
  end

  defp served(%{stack: stack, tenant: tenant}) do
    project =
      Ash.create!(Project, %{owner_ref: tenant.id, name: "bakery"},
        action: :create,
        authorize?: false
      )

    environment =
      Ash.create!(
        Environment,
        %{
          project_id: project.id,
          name: "env-#{System.unique_integer([:positive])}",
          target_stack: :elixir,
          template_name: "elixir",
          idle_timeout_seconds: 300,
          network_allowlist: nil
        },
        action: :create,
        authorize?: false
      )

    hostname = "bakery-#{System.unique_integer([:positive])}.example.com"

    Ash.create!(
      DomainRegistration,
      %{hostname: hostname, kind: :derived, environment_id: environment.id, tenant_id: tenant.id},
      action: :attach,
      authorize?: false
    )

    record =
      Ash.create!(
        SandboxRecord,
        %{
          id: Ash.UUID.generate(),
          owner_ref: tenant.id,
          template_ref: environment.template_name,
          environment_ref: to_string(environment.id),
          mechanism: stack
        },
        action: :provision,
        authorize?: false
      )

    Mechanism.set_status(record, :stopped)

    :ok =
      PageSnapshot.replace(environment.id, tenant.id, [
        %{path: "/", content_type: "text/html; charset=utf-8", body: @home}
      ])

    conn = @endpoint.call(conn(:get, "http://#{hostname}/"), @endpoint.init([]))
    200 = conn.status
    conn.resp_body
  end
end
