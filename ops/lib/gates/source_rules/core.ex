defmodule Ops.Gates.SourceRules.Core do
  @moduledoc "The packages' rules about their own source (`testing/FR-026`)."

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules
  import Ops.Gates.SourceRules, only: [lib: 0, seam: 1]

  @engine "packages/lagrange_engine/lib/lagrange/engine/**/*.ex"
  @session "packages/lagrange_storage/lib/lagrange/storage/workspace/session.ex"
  @invoke "packages/lagrange_model_access/lib/lagrange/model_access/cli/invoke.ex"
  @passkeys "packages/lagrange_kernel/lib/lagrange/passkeys.ex"
  @fetch "packages/lagrange_site/lib/lagrange_site/fetch.ex"
  @mcp "packages/lagrange_engine/lib/lagrange/engine/mcp.ex"
  @tenancy "packages/lagrange_kernel/lib/lagrange/tenancy"

  @product_words ~w(planner coder verifier briefer briefing_answers acceptance_answers
                    design_selection page_collection fullstack_handoff settled_briefing
                    materialized_application)a
  @verdicts [:verifier, :settled_briefing, :materialized_application, "verified"]
  @owned ~w(pipeline.ex pipeline/**/*.ex stage_settlement.ex roles/role.ex
            check.ex check/**/*.ex checks.ex executors/**/*.ex)

  @clients [:Req, :HTTPoison, :Tesla, :Finch, :Mint, :Mojito]
  @erlang_clients [:httpc, :hackney, :gun, :ibrowse]

  @writers ~w(ensure commit build merge fetch_commit publish_ref checkout_slot)
  @higher [:Accounts, :Billing, :Metering, :Storage, :Hosting, :Operators]

  @impl true
  def rules do
    call_sites() ++ seams() ++ engine() ++ tenancy() ++ billing() ++ counted_rules()
  end

  defp counted do
    [
      %{
        name: "no_root_walk",
        globs: ["packages/gatehouse*/lib/**/*.ex", "ops/lib/**/*.ex"],
        baseline: "ops/baselines/root_walks.tsv",
        pred: &walk_node?/1,
        new: "walks a tree from a root",
        one: "walk",
        many: "walks",
        fix:
          "match the glob against Gatehouse.SourceRules.listed/3, or list the file in the " <>
            "no_root_walk seam with its reason (`verification/FR-903`)"
      },
      %{
        name: "elixir_filter",
        globs: ["packages/*/lib/**/*.ex"],
        baseline: "ops/baselines/elixir_filters.tsv",
        pred: &read_then_filter?/1,
        new: "reads every row, then filters or counts them in Elixir",
        one: "read filtered in Elixir",
        many: "reads filtered in Elixir",
        fix:
          "put the filter, aggregate or limit in the query: Ash.Query.filter, an aggregate or " <>
            "a calculation, Ash.count (`gates/FR-1991`)"
      }
    ]
  end

  @wildcards [[:Path], [:Gatehouse, :RawFile], [:RawFile]]
  @lists [{[:File], :ls}, {[:File], :ls!}]
  @in_elixir [:filter, :reject, :count, :find, :group_by]

  defp counted_rules, do: for(c <- counted(), do: rule(c.name, &counted_findings(&1, c)))

  # A hit is in the rule's seam with a reason, or counted in its baseline; the
  # baseline only shrinks (`verification/FR-903`).
  defp counted_findings(root, c) do
    seam = Map.new(seam(c.name))
    rows = rows(root, c.baseline)

    hits =
      for rel <- files(root, c.globs),
          lines = lines(root, rel, {c.name, c.fix}, ast(c.pred)),
          lines != [],
          into: %{},
          do: {rel, Enum.uniq(lines)}

    stale = for rel <- Map.keys(seam) ++ Map.keys(rows), not is_map_key(hits, rel), do: rel

    checked =
      for {rel, lines} <- hits,
          not is_map_key(seam, rel),
          finding <- count_check(rel, lines, rows[rel], c),
          do: finding

    for(
      rel <- Enum.uniq(stale),
      do: %{file: rel, line: nil, message: "permitted or counted, but holds no #{c.one}; drop it"}
    ) ++ checked ++ new_rows(root, rows, c)
  end

  defp count_check(rel, lines, nil, c), do: hit_lines(rel, lines, c.new, c)
  defp count_check(_rel, lines, row, _c) when row == length(lines), do: []

  defp count_check(rel, lines, row, c) when row < length(lines),
    do: hit_lines(rel, lines, "#{c.many} over its baseline row of #{row}", c)

  defp count_check(rel, lines, row, c) do
    n = length(lines)

    [
      %{
        file: rel,
        line: nil,
        message: "baseline row #{row} is above its #{n} #{c.many}; lower it to #{n}"
      }
    ]
  end

  defp hit_lines(rel, lines, what, c),
    do: for(line <- lines, do: %{file: rel, line: line, message: "#{what}; #{c.fix}"})

  # `<path>\t<count>` rows, a `#` line or tail ignored; none when the file is missing.
  defp rows(root, baseline) do
    case File.read(Path.join(root, baseline)) do
      {:ok, text} ->
        for line <- String.split(text, "\n"),
            [rel, count | _] <- [line |> String.replace(~r/\s*#.*/, "") |> String.split("\t")],
            {n, ""} <- [Integer.parse(count)],
            into: %{},
            do: {rel, n}

      {:error, _} ->
        %{}
    end
  end

  # A row the base's copy of the baseline lacks; no base, or a base with no
  # copy (the commit that adds the file), makes none new.
  defp new_rows(root, rows, c) do
    with {:ok, base} <- Gatehouse.Bookkeeping.AtBase.tree(root),
         true <- File.regular?(Path.join(base, c.baseline)) do
      old = rows(base, c.baseline)

      for {rel, _} <- rows,
          not is_map_key(old, rel),
          do: %{file: rel, line: nil, message: "new baseline row; fix the #{c.one} instead"}
    else
      _no_base -> []
    end
  end

  defp read_then_filter?({:|>, _, [rows, step]}), do: in_elixir?(step) and read?(rows)
  defp read_then_filter?({:length, _, [rows]}), do: read?(rows)

  defp read_then_filter?({{:., _, [{:__aliases__, _, [:Enum]}, fun]}, _, [rows | _]})
       when fun in @in_elixir,
       do: read?(rows)

  defp read_then_filter?(_node), do: false

  defp in_elixir?({:length, _, []}), do: true
  defp in_elixir?({{:., _, [{:__aliases__, _, [:Enum]}, fun]}, _, _}), do: fun in @in_elixir
  defp in_elixir?(_node), do: false

  defp read?({:|>, _, [_, call]}), do: read?(call)
  defp read?({{:., _, [{:__aliases__, _, [:Ash]}, fun]}, _, _}), do: fun in [:read, :read!]
  defp read?({{:., _, [{:__aliases__, _, mod}, :all]}, _, _}), do: List.last(mod) == :Repo
  defp read?(_node), do: false

  defp walk_node?({:|>, _, [pattern, call]}), do: wildcard?(call) and walk_pattern?(pattern)

  defp walk_node?({{:., _, [:filelib, fun]}, _, _}), do: fun in [:wildcard, :fold_files]

  defp walk_node?({{:., _, _}, _, [pattern | _]} = call),
    do: wildcard?(call) and not Keyword.keyword?(pattern) and walk_pattern?(pattern)

  defp walk_node?({kind, _, [head, [do: body]]}) when kind in [:def, :defp] do
    {name, _, _} = head_call(head)
    calls = body |> Macro.prewalk([], &{&1, [&1 | &2]}) |> elem(1)

    Enum.any?(calls, &lists?/1) and
      Enum.any?(calls, &match?({^name, _, args} when is_list(args), &1))
  end

  defp walk_node?(_), do: false

  defp head_call({:when, _, [call | _]}), do: call
  defp head_call(call), do: call

  defp wildcard?({{:., _, [{:__aliases__, _, mod}, :wildcard]}, _, _}), do: mod in @wildcards
  defp wildcard?(_), do: false

  defp lists?({{:., _, [{:__aliases__, _, mod}, fun]}, _, _}), do: {mod, fun} in @lists
  defp lists?({{:., _, [:file, :list_dir]}, _, _}), do: true
  defp lists?(_), do: false

  # `**` in any string of the pattern, or no string at all: the glob is data.
  defp walk_pattern?(pattern) do
    {_, strings} =
      Macro.prewalk(pattern, [], fn s, acc -> {s, if(is_binary(s), do: [s | acc], else: acc)} end)

    strings == [] or Enum.any?(strings, &String.contains?(&1, "**"))
  end

  defp call_sites do
    writer = Regex.compile!("Repository\\.(#{Enum.join(@writers, "|")})\\(")

    [
      only_in(
        "repository_writers",
        lib(),
        code(re(writer)),
        seam("repository_writers"),
        "writes a repository outside the workspace session; route it through #{@session} (`accounts/FR-030`)",
        skip: ["packages/lagrange_storage/lib/lagrange/storage/repository.ex"]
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
        "packages/lagrange_engine/lib/lagrange/engine/kernel.ex",
        ast(&match?({{:., _, [{:__aliases__, _, [:Lagrange, :Tracing]}, :setup]}, _, []}, &1)),
        "Lagrange.Engine.Kernel.boot/0 no longer calls Lagrange.Tracing.setup/0"
      ),
      requires(
        "agent_kit_generator",
        "packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.contact.ex",
        text("defmodule"),
        "the contact generator is no longer in the kit"
      ),
      forbids(
        "no_platform_repo",
        "packages/lagrange_{kernel,billing,storage}/lib/**/*.ex",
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
        permitted = "tenancy_names_no_participant" |> seam() |> Map.new()

        for rel <- files(root, ["#{@tenancy}/**/*.ex", "#{@tenancy}.ex"]),
            not is_map_key(permitted, rel),
            segment <-
              Path.join(root, rel)
              |> Gatehouse.Graph.References.walk(Lagrange)
              |> Gatehouse.Graph.References.segments(Lagrange),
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
          "packages/lagrange_billing/lib/lagrange/billing/payments.ex",
          "packages/lagrange_billing/lib/lagrange/billing/billing.ex"
        ],
        text(["YooKassa", "Providers.Stripe", "Providers.Fake"]),
        "names a payment provider; the release configures one (`billing/FR-001`)"
      )
    ]
  end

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
