defmodule Lagrange.ModelAccess.TestSupport.Media do
  @moduledoc """
  What the media gateway's tests share (`model-access/FR-046`..`FR-049`): the
  Gemini credential set or cleared, the provider stubbed with `Req.Test`, an
  image model priced, an in-memory object store, a project, and a run held to
  a budget with a stage open on it.
  """

  alias Lagrange.Engine.Test.Generators
  alias Lagrange.ModelAccess.Images.Gemini

  @png <<0x89, "PNG\r\n", 0x1A, "\n", 0, 0, 0, 13, "IHDR", 0, 0, 0, 1, 0, 0, 0, 1, 8, 2, 0, 0, 0,
         0x90, 0x77, 0x53, 0xDE>>

  @doc "Sets the platform's Gemini credential (or clears it with nil) for this test."
  def credential(key) do
    current = Lagrange.ModelAccess.Config.of(Gemini)

    LagrangeTestKit.Config.with_config(:lagrange_model_access, %{
      Gemini => Keyword.put(current, :api_key, key)
    })
  end

  @doc "A Gemini reply carrying one image."
  def reply do
    %{
      "responseId" => "resp-#{unique()}",
      "modelVersion" => "gemini-nano-banana-2.1",
      "candidates" => [
        %{
          "finishReason" => "STOP",
          "content" => %{
            "role" => "model",
            "parts" => [
              %{"text" => "Here is the image."},
              %{"inlineData" => %{"mimeType" => "image/png", "data" => Base.encode64(@png)}}
            ]
          }
        }
      ],
      "usageMetadata" => %{
        "promptTokenCount" => 400,
        "candidatesTokenCount" => 1320,
        "thoughtsTokenCount" => 0,
        "candidatesTokensDetails" => [
          %{"modality" => "TEXT", "tokenCount" => 200},
          %{"modality" => "IMAGE", "tokenCount" => 1120}
        ]
      }
    }
  end

  @doc "A Gemini reply that blocked the prompt for safety and produced nothing."
  def blocked do
    %{
      "responseId" => "resp-#{unique()}",
      "promptFeedback" => %{"blockReason" => "SAFETY"},
      "usageMetadata" => %{"promptTokenCount" => 12, "totalTokenCount" => 12}
    }
  end

  @doc "Answers every Gemini request with `reply`, sending its path and body to the caller."
  def stub(reply) do
    owner = self()

    Req.Test.stub(Gemini, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(owner, {:gemini, conn.request_path, Jason.decode!(body)})
      Req.Test.json(conn, reply)
    end)
  end

  @doc "Adds a version of the image model the gateway routes to."
  def model! do
    Lagrange.ModelAccess.publish_image_model!(
      %{
        model: "gemini-nano-banana-2.1",
        label: "Nano Banana 2.1",
        enabled: true,
        sizes: [:"1K", :"2K", :"4K"],
        input_usd_per_mtok: Decimal.new("1.50"),
        output_text_usd_per_mtok: Decimal.new("7.50"),
        output_image_usd_per_mtok: Decimal.new("30"),
        markup: Decimal.new("1.0"),
        note: "contract",
        author_id: Ash.UUID.generate()
      },
      authorize?: false
    )
  end

  @doc "An object store held in memory, as the options `Lagrange.Storage.Objects` takes."
  def objects do
    {:ok, store} = Agent.start_link(fn -> %{} end)

    transport = fn
      %{method: :put, key: key, body: body} ->
        Agent.update(store, &Map.put(&1, key, body))
        {:ok, %{status: 200, headers: %{}, body: ""}}

      %{method: :get, key: key} ->
        case Agent.get(store, & &1[key]) do
          nil -> {:ok, %{status: 404, headers: %{}, body: ""}}
          body -> {:ok, %{status: 200, headers: %{}, body: body}}
        end

      %{method: :delete, key: key} ->
        Agent.update(store, &Map.delete(&1, key))
        {:ok, %{status: 204, headers: %{}, body: ""}}
    end

    {store, [transport: transport]}
  end

  @doc "Lets an asset reach 5 GB, the ceiling a product ships."
  def asset_ceiling do
    LagrangeTestKit.Config.with_config(:lagrange_storage, [
      {Lagrange.Storage.Objects,
       Keyword.update(
         Lagrange.Storage.Objects.config(),
         :ceilings,
         [asset: 5_000_000_000],
         &Keyword.put(&1, :asset, 5_000_000_000)
       )}
    ])
  end

  @doc "Has the engine signal runs over the platform's PubSub, as a product wires it."
  def engine_pubsub do
    LagrangeTestKit.Config.with_config(:lagrange_engine, %{
      Lagrange.Engine =>
        Keyword.put(Lagrange.Engine.Config.all(), :pubsub, Lagrange.Platform.PubSub)
    })
  end

  @doc "A project of `tenant`."
  def project(tenant),
    do: Generators.project(owner_ref: tenant.id, name: "media-#{unique()}")

  @doc "Moves `tenant` onto `plan`."
  def plan!(tenant, plan),
    do:
      Lagrange.Tenancy.set_tenant_plan!(tenant, plan,
        actor: Lagrange.Platform.TestSupport.Generators.Accounts.platform_admin()
      )

  @doc "A run of `tenant` admitted with `budget_usd` and started."
  def running(tenant, scope, budget_usd) do
    thread = Generators.thread(scope: scope, project: project(tenant))

    run =
      Lagrange.Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: thread.project_id,
          route: :echo,
          budget_usd: budget_usd,
          instruction: "make a video",
          scope_snapshot: %{"tenant_id" => tenant.id}
        },
        scope: scope
      )

    Lagrange.Engine.start_run!(run, %{current_stage: run.starting_stage}, scope: scope)
  end

  @doc "A stage opened on `run`."
  def stage(run, scope), do: Generators.stage(run: run, scope: scope)

  def reload(run), do: Ash.get!(Lagrange.Engine.Run, run.id, authorize?: false)

  defp unique, do: System.unique_integer([:positive])
end
