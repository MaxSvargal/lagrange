defmodule Ops.Gates.SourceRules.Core do
  @moduledoc "The packages' rules about their own source (`testing/FR-026`)."

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules
  import Ops.Gates.SourceRules, only: [lib: 0, seam: 1]

  @engine "packages/lagrange_engine/lib/lagrange/engine/**/*.ex"
  @session "packages/lagrange_platform/lib/lagrange/storage/workspace/session.ex"
  @invoke "packages/lagrange_model_access/lib/lagrange/model_access/cli/invoke.ex"
  @passkeys "packages/lagrange_platform/lib/lagrange/passkeys.ex"
  @fetch "packages/lagrange_site/lib/lagrange_site/fetch.ex"
  @mcp "packages/lagrange_engine/lib/lagrange/engine/mcp.ex"
  @tenancy "packages/lagrange_platform/lib/lagrange/tenancy"

  @product_words ~w(planner coder verifier briefer briefing_answers acceptance_answers
                    design_selection page_collection fullstack_handoff settled_briefing
                    materialized_application)a
  @verdicts [:verifier, :settled_briefing, :materialized_application, "verified"]
  @event_kinds "apps/axonn/test/axonn/engine/event_kind_test.exs"
  @not_emitters ["run_event.ex", "transcript_payload.ex", "fake.ex"]
  @owned ~w(pipeline.ex pipeline/**/*.ex stage_settlement.ex roles/role.ex
            check.ex check/**/*.ex checks.ex executors/**/*.ex)

  @clients [:Req, :HTTPoison, :Tesla, :Finch, :Mint, :Mojito]
  @erlang_clients [:httpc, :hackney, :gun, :ibrowse]

  @writers ~w(ensure commit build merge fetch_commit publish_ref checkout_slot)
  @higher [:Accounts, :Billing, :Metering, :Storage, :Hosting, :Operators]

  @impl true
  def rules do
    call_sites() ++ seams() ++ engine() ++ tenancy() ++ billing()
  end

  defp call_sites do
    writer = Regex.compile!("Repository\\.(#{Enum.join(@writers, "|")})\\(")

    [
      only_in(
        "repository_writers",
        ["apps/axonn/lib/**/*.ex", "apps/axonn_web/lib/**/*.ex", "packages/*/lib/**/*.ex"],
        code(re(writer)),
        seam("repository_writers"),
        "writes a repository outside the workspace session; route it through #{@session} (`accounts/FR-030`)",
        skip: ["packages/lagrange_platform/lib/lagrange/storage/repository.ex"]
      ),
      only_in(
        "one_metering_seam",
        lib(),
        code(re(~r/(?<!def |@spec )record_delegated\(/)),
        seam("one_metering_seam"),
        "records delegated consumption outside #{@invoke} (`accounts/FR-030`)"
      ),
      only_in(
        "one_webauthn_seam",
        lib(),
        code(re(~r/\bWax\.|\bCBOR\./)),
        seam("one_webauthn_seam"),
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
        seam("http_seam"),
        "reaches the network without Lagrange.Http or LagrangeSite.Fetch (`agents/FR-318`)",
        exact: true
      ),
      requires(
        "http_seam",
        @fetch,
        ast(&resolves_address?/1),
        "no longer resolves the address it connects to (`agents/FR-318`)"
      ),
      only_in(
        "one_prose_payload",
        lib(),
        re(~r/Prose\.(opening_)?payload\(/),
        seam("one_prose_payload"),
        "builds a streaming payload; streaming text goes through Prose.buffer_text/5 (`agents/FR-432`)"
      ),
      requires(
        "one_currency",
        "packages/lagrange_model_access/lib/lagrange/model_access/consumption.ex",
        text(~s("USD")),
        "no longer writes \"USD\" as the currency of reported cost"
      ),
      forbids(
        "one_currency",
        "packages/lagrange_model_access/lib/lagrange/model_access/consumption.ex",
        re(~r/"(?!USD")[A-Z]{3}"/),
        "names a currency other than USD; the denomination is closed at one member"
      ),
      requires(
        "tracing_wired",
        "packages/lagrange_model_access/lib/lagrange/model_access/platform_application.ex",
        ast(&match?({{:., _, [{:__aliases__, _, [:Lagrange, :Tracing]}, :setup]}, _, []}, &1)),
        "Lagrange.Platform.Application.boot!/0 no longer calls Lagrange.Tracing.setup/0"
      ),
      requires(
        "tracing_wired",
        "apps/axonn/lib/axonn/application.ex",
        ast(
          &match?(
            {{:., _, [{:__aliases__, _, [:Lagrange, :Platform, :Application]}, :boot!]}, _, []},
            &1
          )
        ),
        "Axonn.Application.start/2 no longer calls Lagrange.Platform.Application.boot!/0"
      ),
      requires(
        "agent_kit_generator",
        "packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.contact.ex",
        text("defmodule"),
        "the contact generator is no longer in the kit (`design/FR-319`)"
      ),
      forbids(
        "no_platform_repo",
        "packages/lagrange_platform/lib/**/*.ex",
        re(~r/\bAxonn\.Repo\b/),
        "the platform package names Axonn.Repo (`platform/FR-009`)"
      ),
      only_in(
        "no_runtime_atoms",
        lib(),
        &runtime_atom_lines/1,
        seam("no_runtime_atoms"),
        "makes an atom at run time from a value; atoms are never collected, so key by " <>
          "string or look up a known atom with String.to_existing_atom/1",
        exact: true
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
        seam("pipeline_readers"),
        "reads the default pipeline; pass the run's pipeline instead",
        exact: true
      ),
      forbids(
        "no_provider_env",
        @engine,
        text(["provider_env", "Providers.env", "ModelAccess.Providers"]),
        "the engine names the provider environment (`engine/FR-441`)"
      ),
      forbids(
        "no_pipeline_compile_env",
        @engine,
        re(~r/compile_env!?\(\s*:axonn\s*,\s*:(pipeline|pipelines|retired_pipelines)\b/),
        "reads a pipeline through compile_env"
      ),
      forbids(
        "no_direct_api_dispatch",
        "packages/lagrange_engine/lib/lagrange/engine/roles/model.ex",
        section("defp dispatch(context", nil, text("ReqLLM")),
        "the delegated dispatch clause mentions ReqLLM, or is gone; no fallback from the CLI to direct HTTP (`model-access/FR-014`)"
      ),
      requires(
        "mcp_run_scope",
        @mcp,
        text("Tools.exposed"),
        "the MCP server's run scope is no longer the pipeline's exposed tools (`engine/FR-414`)"
      ),
      forbids(
        "mcp_run_scope",
        @mcp,
        re(~r/run:\s*\[\s*GenerateImage/),
        "the MCP server lists a run scope of its own (`engine/FR-414`)"
      ),
      forbids(
        "mcp_names_no_product",
        @mcp,
        ast(&match?({:__aliases__, _, [:Axonn, p | _]} when p in [:Build, :Design, :Studio], &1)),
        "the MCP server names a product (`engine/FR-414`)"
      ),
      forbids(
        "engine_names_no_product_word",
        @engine,
        ast(&(&1 in @product_words)),
        "holds a word a product declares (`engine/FR-391`, `engine/FR-428`)"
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
        Enum.map(@owned, &"packages/lagrange_engine/lib/lagrange/engine/#{&1}"),
        ast(&(&1 in @verdicts)),
        "routing or settlement names a build verdict (`agents/FR-412`)"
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
          "packages/lagrange_platform/lib/lagrange/billing/payments.ex",
          "packages/lagrange_platform/lib/lagrange/billing/billing.ex"
        ],
        text(["YooKassa", "Providers.Stripe", "Providers.Fake"]),
        "names a payment provider; the release configures one (`billing/FR-001`)"
      )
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

    case files(root, "{apps,packages}/*/lib/{axonn,lagrange}/#{emitter}") do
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

  @doc "The lines inside a function body that make an atom from a value at run time."
  def runtime_atom_lines(source) do
    case Code.string_to_quoted(source, columns: false) do
      {:ok, quoted} -> quoted |> outside_functions() |> Enum.sort() |> Enum.dedup()
      {:error, _} -> []
    end
  end

  @compile_time [:quote, :unquote, :defmacro, :defmacrop, :@]

  defp outside_functions(quoted) do
    {_, lines} =
      Macro.prewalk(quoted, [], fn
        {form, _, _}, acc when form in @compile_time -> {nil, acc}
        {form, _, [_head, body]}, acc when form in [:def, :defp] -> {nil, in_body(body, acc)}
        node, acc -> {node, acc}
      end)

    lines
  end

  defp in_body(body, acc) do
    {_, lines} =
      Macro.prewalk(body, acc, fn
        {form, _, _}, acc when form in @compile_time ->
          {nil, acc}

        node, acc ->
          if runtime_atom?(node), do: {node, [line(node) | acc]}, else: {node, acc}
      end)

    lines
  end

  defp line({_, meta, _}), do: meta[:line]

  defp runtime_atom?({{:., _, [{:__aliases__, _, [mod]}, :to_atom]}, _, args})
       when mod in [:String, :List],
       do: not match?([literal] when is_binary(literal) or is_list(literal), args)

  defp runtime_atom?({{:., _, [:erlang, fun]}, _, _args})
       when fun in [:binary_to_atom, :list_to_atom],
       do: true

  defp runtime_atom?({{:., _, [{:__aliases__, _, [:Module]}, :concat]}, _, args}),
    do: not Enum.all?(args, &literal_name?/1)

  defp runtime_atom?({_call, meta, args}) when is_list(meta) and is_list(args),
    do: Enum.any?(args, &(is_list(&1) and {:keys, :atoms} in &1))

  defp runtime_atom?(_node), do: false

  defp literal_name?(name) when is_atom(name) or is_binary(name), do: true
  defp literal_name?({:__aliases__, _, parts}), do: Enum.all?(parts, &is_atom/1)
  defp literal_name?({:__MODULE__, _, context}) when is_atom(context), do: true
  defp literal_name?(names) when is_list(names), do: Enum.all?(names, &literal_name?/1)
  defp literal_name?(_name), do: false

  @doc "Whether `source` calls an HTTP client directly."
  def speaks_http?(source), do: ast(&http_node?/1).(source) != []

  defp named_contexts(source) do
    ~r/Axonn\.([A-Z]\w*)/
    |> Regex.scan(source)
    |> Enum.map(&Enum.at(&1, 1))
    |> Enum.uniq()
    |> Kernel.--(~w(Tenancy Resource Repo Config))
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
