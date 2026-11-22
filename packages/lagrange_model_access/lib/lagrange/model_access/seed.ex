defmodule Lagrange.ModelAccess.Seed do
  @moduledoc """
  The shipped depth of each sold plan (`model-access/FR-035`): one
  `Lagrange.ModelAccess.PlanCap` per plan and the plan-scoped profile layers
  that raise a paid plan's agents above the shipped defaults; and the image
  models' first prices (`model-access/FR-036`).

  A plan whose current caps an operator published keeps them; a plan with
  none, or whose current row is still the shipped "no clamp" one, gets the
  shipped caps. A layer is seeded only for a plan and subject that never had
  one, so an operator's layer, or its retirement, stands. Safe on every
  deploy.

  Tier bindings are not seeded. A tier with no row is bound by this
  environment's `Cli.Args` configuration (`Profiles.Defaults.tiers/0`), and
  a seeded row would freeze that binding against a later configuration
  change.
  """
  @moduledoc tier: :public

  require Ash.Query

  alias Lagrange.Engine.Profiles.Layer
  alias Lagrange.Tenancy.Plans

  @shipped "00000000-0000-0000-0000-000000000000"
  @no_clamp "shipped: no clamp"
  @note "shipped: plan depth"

  @caps %{
    free: %{
      max_tier: :balanced,
      max_effort: "high",
      stage_budget_usd: Decimal.new(10),
      run_budget_usd: Decimal.new(10)
    },
    pro: %{
      max_tier: :reasoning,
      max_effort: "xhigh",
      stage_budget_usd: Decimal.new(20),
      run_budget_usd: Decimal.new(20)
    },
    business: %{
      max_tier: :reasoning,
      max_effort: "xhigh",
      stage_budget_usd: Decimal.new(40),
      run_budget_usd: Decimal.new(40)
    },
    enterprise: %{
      max_tier: :reasoning,
      max_effort: "max",
      stage_budget_usd: nil,
      run_budget_usd: nil,
      fast_output: true
    }
  }

  @layers %{
    free: %{"image.generate" => %{"image" => %{"max_size" => "1K"}}},
    pro: %{
      "planner" => %{"ladder" => [%{"effort" => "high"}]},
      "coder" => %{"ladder" => [%{"effort" => "high"}, %{"effort" => "xhigh"}]},
      "verifier" => %{"ladder" => [%{"effort" => "high"}]}
    },
    business: %{
      "planner" => %{"tier" => "reasoning", "ladder" => [%{"effort" => "high"}]},
      "coder" => %{
        "tier" => "reasoning",
        "ladder" => [%{"effort" => "high"}, %{"effort" => "xhigh"}]
      },
      "verifier" => %{"ladder" => [%{"effort" => "high"}]}
    },
    enterprise: %{
      "planner" => %{"tier" => "reasoning", "ladder" => [%{"effort" => "xhigh"}]},
      "coder" => %{
        "tier" => "reasoning",
        "ladder" => [%{"effort" => "xhigh"}, %{"effort" => "max"}]
      },
      "verifier" => %{"tier" => "reasoning", "ladder" => [%{"effort" => "high"}]}
    }
  }

  @image_models [
    {"gemini-nano-banana-2.1", "Nano Banana 2.1", true, [:"1K", :"2K", :"4K"],
     {"1.50", "7.50", "30"}},
    {"gemini-3.1-flash-image", "Gemini 3.1 Flash Image", true, [:"0.5K", :"1K", :"2K", :"4K"],
     {"0.50", "3.00", "60"}},
    {"gemini-3.1-flash-lite-image", "Gemini 3.1 Flash Lite Image", true, [:"1K"],
     {"0.25", "1.50", "30"}},
    {"gemini-3-pro-image", "Gemini 3 Pro Image", false, [:"1K", :"2K", :"4K"],
     {"2.00", "12.00", "120"}}
  ]

  @doc "The author id of a row the platform shipped."
  @spec shipped_author() :: String.t()
  def shipped_author, do: @shipped

  @doc "The shipped caps of `plan`."
  @spec caps(Plans.key()) :: map()
  def caps(plan), do: Map.fetch!(@caps, plan)

  @doc """
  Publishes the shipped caps and layers where none stand; returns the plans
  whose caps were written and kept, and the `{plan, subject}` layers written.
  """
  @spec run() ::
          {:ok,
           %{
             created: [atom()],
             kept: [atom()],
             layers: [{atom(), String.t()}],
             image_models: [String.t()]
           }}
  def run do
    current = Map.new(Lagrange.ModelAccess.current_plan_caps!(authorize?: false), &{&1.plan, &1})

    {created, kept} =
      Enum.split_with(Plans.keys(), fn plan -> replaceable?(plan, Map.get(current, plan)) end)

    for plan <- created do
      Lagrange.ModelAccess.publish_plan_cap!(
        Map.merge(caps(plan), %{plan: plan, note: @note, author_id: @shipped}),
        authorize?: false
      )
    end

    {:ok,
     %{created: created, kept: kept, layers: seed_layers(), image_models: seed_image_models()}}
  end

  defp replaceable?(_plan, nil), do: true
  defp replaceable?(_plan, %{author_id: @shipped, note: @no_clamp}), do: true

  # The shipped depth from before plans carried a run budget or fast output
  # gains them.
  defp replaceable?(plan, %{author_id: @shipped, note: @note} = cap) do
    shipped = caps(plan)

    (is_nil(cap.run_budget_usd) and not is_nil(shipped.run_budget_usd)) or
      (cap.fast_output != true and Map.get(shipped, :fast_output, false))
  end

  defp replaceable?(_plan, _operator_or_shipped_depth), do: false

  defp seed_layers do
    for plan <- Plans.keys(),
        {subject, settings} <- Enum.sort(Map.get(@layers, plan, %{})),
        Lagrange.Engine.Profiles.Subjects.valid?(subject),
        not layered?(plan, subject) do
      Lagrange.Engine.publish_profile_layer!(
        %{
          subject: subject,
          scope_kind: :plan,
          scope_key: Atom.to_string(plan),
          settings: settings,
          note: @note,
          author_id: @shipped
        },
        authorize?: false
      )

      {plan, subject}
    end
  end

  defp seed_image_models do
    for {model, label, enabled, sizes, {input, text, image}} <- @image_models,
        not Ash.exists?(
          Ash.Query.filter(Lagrange.ModelAccess.ImageModel, model == ^model),
          authorize?: false
        ) do
      Lagrange.ModelAccess.publish_image_model!(
        %{
          model: model,
          label: label,
          enabled: enabled,
          sizes: sizes,
          input_usd_per_mtok: Decimal.new(input),
          output_text_usd_per_mtok: Decimal.new(text),
          output_image_usd_per_mtok: Decimal.new(image),
          markup: Decimal.new(1),
          note: @note,
          author_id: @shipped
        },
        authorize?: false
      )

      model
    end
  end

  defp layered?(plan, subject) do
    key = Atom.to_string(plan)

    Layer
    |> Ash.Query.filter(subject == ^subject and scope_kind == :plan and scope_key == ^key)
    |> Ash.exists?(authorize?: false)
  end
end
