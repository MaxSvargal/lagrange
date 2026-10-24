defmodule Ops.Gates.SourceRules.Core do
  @moduledoc "The core app's and the packages' rules about their own source (`testing/FR-026`)."

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules
  import Ops.Gates.SourceRules, only: [lib: 0]

  @engine "packages/axonn_engine/lib/axonn/engine/**/*.ex"
  @session "packages/axonn_platform/lib/axonn/storage/workspace/session.ex"
  @invoke "packages/axonn_model_access/lib/axonn/model_access/cli/invoke.ex"
  @candidates "apps/axonn/lib/axonn/design/reference/candidates.ex"
  @passkeys "packages/axonn_platform/lib/axonn/passkeys.ex"
  @document "apps/axonn/lib/axonn/design/materializer/document.ex"
  @fetch "packages/axonn_site/lib/axonn_site/fetch.ex"
  @mcp "packages/axonn_engine/lib/axonn/engine/mcp.ex"
  @tenancy "packages/axonn_platform/lib/axonn/tenancy"
  @skill "apps/axonn/priv/design/frontend_design/SKILL.md"
  @environment "apps/axonn/lib/axonn/design/skills/_shared/environment.md"

  @product_words ~w(planner coder verifier briefer briefing_answers acceptance_answers
                    design_selection page_collection fullstack_handoff settled_briefing
                    materialized_application)a
  @verdicts [:verifier, :settled_briefing, :materialized_application, "verified"]
  @event_kinds "apps/axonn/test/axonn/engine/event_kind_test.exs"
  @not_emitters ["run_event.ex", "transcript_payload.ex", "fake.ex"]
  @owned ~w(pipeline.ex pipeline/**/*.ex stage_settlement.ex roles/role.ex
            check.ex check/**/*.ex checks.ex executors/**/*.ex)

  @http_seam %{
    "packages/axonn_platform/lib/axonn/http.ex" =>
      "the service seam: one timeout, one body cap and one error shape for " <>
        "every port's Http adapter",
    "packages/axonn_platform/lib/axonn/storage/objects.ex" =>
      "speaks S3 through ReqS3's signing steps; the store is this " <>
        "platform's own bucket, not a service a person names",
    "apps/axonn/lib/axonn/routing/caddy_client.ex" =>
      "writes routes to the edge proxy's admin API over a unix socket, which " <>
        "Finch dials and Axonn.Http's options do not; it is this platform's " <>
        "own proxy, not an outside service",
    "apps/axonn/lib/mix/tasks/axonn.design.refresh_font_catalog.ex" =>
      "an operator's mix task that refreshes a checked-in catalog; it never " <>
        "runs in the product",
    "apps/axonn/lib/mix/tasks/design.vendor_tailwind.ex" =>
      "an operator's mix task that vendors a pinned build into the tree; it " <>
        "never runs in the product",
    "packages/axonn_site/lib/axonn_site/fetch.ex" =>
      "the seam itself: it connects to the address `Address.resolve/2` " <>
        "returned, follows redirects by hand and caps the body",
    "apps/axonn/lib/axonn/hosting/probe.ex" =>
      "polls a generated app this platform is running on loopback; it is a " <>
        "readiness gate, not a reference fetch, and no designer names its address",
    "packages/axonn_model_access/lib/axonn/model_access/api/provider/anthropic.ex" =>
      "streams the model's reply as server-sent events while it arrives, " <>
        "which Axonn.Http's capped body cannot",
    "packages/axonn_ai/lib/axonn_ai/gateway.ex" =>
      "a tenant application's client of the platform's gateway; an " <>
        "installable package may not depend on Axonn.Http (`platform/FR-011`)",
    "packages/axonn_payments/lib/axonn_payments/http.ex" =>
      "a tenant application's seam to its payment provider, with its own " <>
        "body cap; an installable package may not depend on Axonn.Http (`platform/FR-011`)"
  }

  @clients [:Req, :HTTPoison, :Tesla, :Finch, :Mint, :Mojito]
  @erlang_clients [:httpc, :hackney, :gun, :ibrowse]

  @pipeline_readers ~w(
    apps/axonn/lib/axonn/studio/workers/send_held_brief_now_worker.ex
    apps/axonn/lib/axonn/studio/workers/start_held_brief_worker.ex
    packages/axonn_engine/lib/axonn/engine/atlas.ex
    packages/axonn_engine/lib/axonn/engine/atlas/live.ex
    packages/axonn_engine/lib/axonn/engine/changes/tell_phase_of_expiry.ex
    packages/axonn_engine/lib/axonn/engine/conversation.ex
    packages/axonn_engine/lib/axonn/engine/pause.ex
    packages/axonn_engine/lib/axonn/engine/pipeline.ex
    packages/axonn_engine/lib/axonn/engine/profiles/defaults.ex
    packages/axonn_engine/lib/axonn/engine/profiles/subjects.ex
    packages/axonn_engine/lib/axonn/engine/prompt.ex
    packages/axonn_engine/lib/axonn/engine/prompt/subject.ex
    packages/axonn_engine/lib/axonn/engine/restore.ex
    packages/axonn_engine/lib/axonn/engine/routes/check.ex
    packages/axonn_engine/lib/axonn/engine/run_workspace.ex
    packages/axonn_engine/lib/axonn/engine/stage_tools.ex
  )

  @writers ~w(ensure commit build merge fetch_commit publish_ref checkout_slot)
  @higher [:Accounts, :Billing, :Metering, :Storage, :Hosting, :Operators]
  @paragraph_floor 40

  @impl true
  def rules do
    call_sites() ++ seams() ++ engine() ++ hosting() ++ tenancy() ++ billing() ++ documents()
  end

  defp call_sites do
    writer = Regex.compile!("Repository\\.(#{Enum.join(@writers, "|")})\\(")

    [
      only_in(
        "repository_writers",
        ["apps/axonn/lib/**/*.ex", "apps/axonn_web/lib/**/*.ex", "packages/*/lib/**/*.ex"],
        code(re(writer)),
        [@session],
        "writes a repository outside the workspace session; route it through #{@session} (`accounts/FR-030`)",
        skip: ["packages/axonn_platform/lib/axonn/storage/repository.ex"]
      ),
      only_in(
        "one_metering_seam",
        lib(),
        code(re(~r/(?<!def |@spec )record_delegated\(/)),
        [@invoke],
        "records delegated consumption outside #{@invoke} (`accounts/FR-030`)"
      ),
      only_in(
        "one_reference_search",
        lib(),
        code(re(~r/Discovery\.search\(/)),
        [@candidates],
        "searches for references outside #{@candidates} (`accounts/FR-030`)"
      ),
      only_in(
        "one_webauthn_seam",
        lib(),
        code(re(~r/\bWax\.|\bCBOR\./)),
        [@passkeys],
        "speaks WebAuthn outside #{@passkeys} (`accounts/FR-030`)"
      )
    ] ++
      for {name, rel, regex} <-
            Enum.map(
              @writers,
              &{"repository_writers", @session, Regex.compile!("Repository\\.#{&1}\\(")}
            ) ++
              [
                {"one_metering_seam", @invoke, ~r/record_delegated\(/},
                {"one_reference_search", @candidates, ~r/Discovery\.search\(/},
                {"one_webauthn_seam", @passkeys, ~r/\bWax\.authenticate\(/},
                {"one_webauthn_seam", @passkeys, ~r/\bCBOR\.decode\(/}
              ] do
        requires(
          name,
          rel,
          code(re(regex)),
          "no #{inspect(regex)} found; the boundary's search is broken and passes over nothing"
        )
      end
  end

  defp seams do
    [
      only_in(
        "http_seam",
        lib(),
        ast(&http_node?/1),
        @http_seam,
        "reaches the network without Axonn.Http or AxonnSite.Fetch (`agents/FR-318`)",
        exact: true
      ),
      requires(
        "http_seam",
        @fetch,
        ast(&resolves_address?/1),
        "no longer resolves the address it connects to (`agents/FR-318`)"
      ),
      only_in(
        "refero_endpoint",
        "{apps,packages}/*/lib/**/*.{ex,exs}",
        text("api.refero.design"),
        ["apps/axonn/lib/axonn/design/refero/http.ex"],
        "names Refero's address; reach it through Axonn.Design.Refero.Research (`design/FR-056/S3`)",
        exact: true
      ),
      only_in(
        "unfence_callers",
        lib(),
        text("unfence("),
        [@document, "apps/axonn/lib/axonn/design/materializer/instrumentation.ex"],
        "calls `unfence/1`, which has one caller",
        exact: true
      ),
      only_in(
        "one_prose_payload",
        lib(),
        re(~r/Prose\.(opening_)?payload\(/),
        ["packages/axonn_engine/lib/axonn/engine/roles/model/prose.ex"],
        "builds a streaming payload; streaming text goes through Prose.buffer_text/5 (`agents/FR-432`)"
      ),
      requires(
        "one_currency",
        "packages/axonn_model_access/lib/axonn/model_access/consumption.ex",
        text(~s("USD")),
        "no longer writes \"USD\" as the currency of reported cost"
      ),
      forbids(
        "one_currency",
        "packages/axonn_model_access/lib/axonn/model_access/consumption.ex",
        re(~r/"(?!USD")[A-Z]{3}"/),
        "names a currency other than USD; the denomination is closed at one member"
      ),
      requires(
        "tracing_wired",
        "packages/axonn_model_access/lib/axonn/model_access/platform_application.ex",
        ast(&match?({{:., _, [{:__aliases__, _, [:Axonn, :Tracing]}, :setup]}, _, []}, &1)),
        "Axonn.Platform.Application.boot!/0 no longer calls Axonn.Tracing.setup/0"
      ),
      requires(
        "tracing_wired",
        "apps/axonn/lib/axonn/application.ex",
        ast(
          &match?(
            {{:., _, [{:__aliases__, _, [:Axonn, :Platform, :Application]}, :boot!]}, _, []},
            &1
          )
        ),
        "Axonn.Application.start/2 no longer calls Axonn.Platform.Application.boot!/0"
      ),
      requires(
        "agent_kit_generator",
        "packages/axonn_gen/lib/mix/tasks/axonn_gen.gen.contact.ex",
        text("defmodule"),
        "the contact generator is no longer in the kit (`design/FR-319`)"
      ),
      forbids(
        "no_platform_repo",
        "packages/axonn_platform/lib/**/*.ex",
        re(~r/\bAxonn\.Repo\b/),
        "the platform package names Axonn.Repo (`platform/FR-009`)"
      ),
      forbids(
        "engine_events_named",
        lib(),
        text("[:axonn, :agents"),
        "an event is still named [:axonn, :agents]"
      )
    ]
  end

  defp engine do
    [
      only_in(
        "pipeline_readers",
        lib(),
        re(
          ~r/Pipeline\.(stages|head)\(\)|Pipelines\.(lifecycle|restore|prompt_source|profile_source|observer|workspace_precondition|stages)\(\)/
        ),
        @pipeline_readers,
        "reads the default pipeline; pass the run's pipeline instead",
        exact: true
      ),
      forbids(
        "no_provider_env",
        @engine,
        text(["provider_env", "Providers.env", "ModelAccess.Providers"]),
        "the engine names the provider environment (`agents/FR-441`)"
      ),
      forbids(
        "no_pipeline_compile_env",
        @engine,
        re(~r/compile_env!?\(\s*:axonn\s*,\s*:(pipeline|pipelines|retired_pipelines)\b/),
        "reads a pipeline through compile_env"
      ),
      forbids(
        "no_role_prompt_heredoc",
        "apps/axonn/lib/axonn/build/roles/*.ex",
        text(~s(prompt = """)),
        "builds a prompt from a heredoc; it belongs in the role's method.md (`agents/FR-290`)"
      ),
      forbids(
        "no_direct_api_dispatch",
        "packages/axonn_engine/lib/axonn/engine/roles/model.ex",
        section("defp dispatch(context", nil, text("ReqLLM")),
        "the delegated dispatch clause mentions ReqLLM, or is gone; no fallback from the CLI to direct HTTP (`model-access/FR-014`)"
      ),
      requires(
        "mcp_run_scope",
        @mcp,
        text("Tools.exposed"),
        "the MCP server's run scope is no longer the pipeline's exposed tools (`agents/FR-414`)"
      ),
      forbids(
        "mcp_run_scope",
        @mcp,
        re(~r/run:\s*\[\s*GenerateImage/),
        "the MCP server lists a run scope of its own (`agents/FR-414`)"
      ),
      forbids(
        "mcp_names_no_product",
        @mcp,
        ast(&match?({:__aliases__, _, [:Axonn, p | _]} when p in [:Build, :Design, :Studio], &1)),
        "the MCP server names a product (`agents/FR-414`)"
      ),
      forbids(
        "engine_names_no_product_word",
        @engine,
        ast(&(&1 in @product_words)),
        "holds a word a product declares (`agents/FR-391`, `agents/FR-428`)"
      ),
      forbids(
        "engine_names_no_product_word",
        "ops/baselines/engine_product_words.tsv",
        fn _ -> [1] end,
        "the product-word baseline is back; the engine holds no product word"
      ),
      rule("event_kind_emitters", &event_kind_emitters/1),
      forbids(
        "engine_reads_no_verdict",
        Enum.map(@owned, &"packages/axonn_engine/lib/axonn/engine/#{&1}"),
        ast(&(&1 in @verdicts)),
        "routing or settlement names a build verdict (`agents/FR-412`)"
      )
    ]
  end

  defp hosting do
    sweep = "apps/axonn/lib/axonn/hosting/workers/idle_sandbox_sweep_worker.ex"

    [
      forbids(
        "mechanism_ref_opaque",
        "apps/axonn/lib/axonn/hosting/**/*.ex",
        &parses_mechanism_ref/1,
        "parses mechanism_ref; outside its mechanism it is stored, compared and handed back"
      ),
      requires(
        "mechanism_ref_opaque",
        "apps/axonn/lib/axonn/hosting/reconcile.ex",
        text(["MapSet.member?", " in "]),
        "reconciliation no longer compares mechanism refs"
      ),
      forbids(
        "one_stop_path",
        sweep,
        text([":mark_stopped", ":mark_stopping"]),
        "the sweep writes a sandbox state itself; Lifecycle.stop_sandbox/2 is the one stop path"
      ),
      requires(
        "one_stop_path",
        sweep,
        text("Lifecycle.stop_sandbox("),
        "the sweep calls Lifecycle.stop_sandbox/2 other than exactly once",
        1
      )
    ]
  end

  defp tenancy do
    [
      rule("removal_names_no_context", fn root ->
        for file <- ~w(purge.ex content.ex),
            rel = Path.join(@tenancy, file),
            named <- lines(root, rel, "removal_names_no_context", &named_contexts/1),
            do: %{file: rel, line: nil, message: "names Axonn.#{named} (`tenancy/FR-016`)"}
      end),
      rule("tenancy_names_no_participant", fn root ->
        for rel <- files(root, ["#{@tenancy}/**/*.ex", "#{@tenancy}.ex"]),
            segment <- Ops.DomainGraph.references(Path.join(root, rel)),
            segment in @higher,
            uniq: true,
            do: %{
              file: rel,
              line: nil,
              message:
                "Tenancy names Axonn.#{segment}; participants are configured (`platform/FR-013`)"
            }
      end)
    ]
  end

  defp billing do
    [
      forbids(
        "billing_names_no_provider",
        [
          "packages/axonn_platform/lib/axonn/billing/payments.ex",
          "packages/axonn_platform/lib/axonn/billing/billing.ex"
        ],
        text(["YooKassa", "Providers.Stripe", "Providers.Fake"]),
        "names a payment provider; the release configures one (`billing/FR-001`)"
      )
    ]
  end

  defp documents do
    [
      forbids(
        "one_document_boundary",
        lib() |> List.wrap() |> Enum.concat(["apps/*/assets/js/**/*.js"]),
        text("<[A-Za-z!"),
        "a second copy of the element-shaped-bytes rule; the boundary is Document.document_span/1"
      ),
      only_in(
        "one_document_boundary",
        lib(),
        text(["<!doctype\\s+html", "<\\/html\\s*>"]),
        [@document],
        "anchors on a document opener; only Axonn.Design.Materializer.Document does",
        exact: true
      ),
      forbids(
        "composed_method",
        "apps/axonn/lib/axonn/build/roles/*/method.md",
        text("frontend-design:excerpt"),
        "carries a pasted excerpt of the vendored skill (`design/021-FR-040/S3`)"
      ),
      rule("composed_method", fn root ->
        shared =
          for rel <- [@skill, @environment],
              path = Path.join(root, rel),
              File.regular?(path),
              paragraph <- paragraphs(File.read!(path)),
              do: paragraph

        for rel <- files(root, "apps/axonn/lib/axonn/design/skills/*/method.md"),
            own = File.read!(Path.join(root, rel)),
            copied = Enum.filter(shared, &String.contains?(own, &1)),
            copied != [],
            do: %{
              file: rel,
              line: nil,
              message:
                "repeats #{length(copied)} paragraph(s) of the shared method, first: #{String.slice(hd(copied), 0, 80)} (`design/021-FR-040/S3`)"
            }
      end)
    ]
  end

  @doc "Each `@kinds` row of the event-kind test against the engine: a named emitter emits its kind, and a kind with none is unmentioned (SC-008)."
  def event_kind_emitters(root) do
    for row <- event_kind_rows(root), finding <- emitter_findings(root, row), do: finding
  end

  defp event_kind_rows(root) do
    {_, rows} =
      root
      |> Path.join(@event_kinds)
      |> File.read!()
      |> Code.string_to_quoted!()
      |> Macro.prewalk(nil, fn
        {:@, _, [{:kinds, _, [rows]}]} = node, nil when is_list(rows) -> {node, rows}
        node, acc -> {node, acc}
      end)

    for {:%{}, _, fields} <- rows || [], do: Map.new(fields)
  end

  defp emitter_findings(root, %{kind: kind, emitter: :none}) do
    for rel <- files(root, @engine),
        Path.basename(rel) not in @not_emitters,
        File.read!(Path.join(root, rel)) =~ ~r/:#{kind}\b/,
        do: %{
          file: rel,
          line: nil,
          message: "mentions #{kind}, which #{@event_kinds} records as having no emitter"
        }
  end

  defp emitter_findings(root, %{kind: kind, emitter: emitter}) when is_binary(emitter) do
    emits = ~r/(emit[a-z_]*\([^)]*|kind:\s*|\{\s*):#{kind}\b/

    case files(root, "{apps,packages}/*/lib/axonn/#{emitter}") do
      [] ->
        [
          %{
            file: @event_kinds,
            line: nil,
            message: "#{kind} names #{emitter}, which no app or package holds"
          }
        ]

      rels ->
        if Enum.any?(rels, &(File.read!(Path.join(root, &1)) =~ emits)),
          do: [],
          else: [
            %{
              file: hd(rels),
              line: nil,
              message: "does not emit #{kind}, which #{@event_kinds} names it as emitting"
            }
          ]
    end
  end

  defp emitter_findings(_root, _row), do: []

  @doc "Whether `source` calls an HTTP client directly."
  def speaks_http?(source), do: ast(&http_node?/1).(source) != []

  @doc "The lines of `source` that parse a `mechanism_ref`."
  def parses_mechanism_ref(source) do
    patterns = [
      ~r/String\.(split|slice|at|starts_with\?|ends_with\?|contains\?)\s*\(\s*[^)]*mechanism_ref/,
      ~r/mechanism_ref\s*=~/,
      ~r/Regex\.\w+\([^)]*mechanism_ref/,
      ~r/:erlang\.list_to_pid|IEx\.Helpers\.pid|String\.to_charlist\s*\([^)]*mechanism_ref/,
      ~r/<<[^>]*>>\s*=\s*[^=]*mechanism_ref/
    ]

    for {line, n} <- Enum.with_index(String.split(source, "\n"), 1),
        String.contains?(line, "mechanism_ref"),
        not String.starts_with?(String.trim(line), "#"),
        Enum.any?(patterns, &(line =~ &1)),
        do: n
  end

  defp named_contexts(source) do
    ~r/Axonn\.([A-Z]\w*)/
    |> Regex.scan(source)
    |> Enum.map(&Enum.at(&1, 1))
    |> Enum.uniq()
    |> Kernel.--(~w(Tenancy Resource Repo Config))
  end

  defp paragraphs(text) do
    text
    |> String.split(~r/\n\s*\n/)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(byte_size(&1) < @paragraph_floor))
    |> Enum.reject(&String.starts_with?(&1, "#"))
  end

  defp http_node?({{:., _, [{:__aliases__, _, [head | _]}, fun]}, _, _}) when is_atom(fun),
    do: head in @clients

  defp http_node?({{:., _, [head, fun]}, _, _}) when is_atom(head) and is_atom(fun),
    do: head in @erlang_clients

  defp http_node?(_), do: false

  defp resolves_address?({{:., _, [{:__aliases__, _, parts}, :resolve]}, _, _}),
    do: parts in [[:Address], [:Axonn, :Design, :Reference, :Address]]

  defp resolves_address?(_), do: false
end
