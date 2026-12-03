defmodule Lagrange.ModelAccess.MediaProviderPayloadAuditTest do
  @moduledoc """
  `model-access/FR-058`: what each real provider sends holds no tenant or run
  field, even when the request it is given carries one.
  """
  # Sync: app_env -- Media.providers/0 reads the node's routes.
  use ExUnit.Case, async: false

  alias Lagrange.ModelAccess.Media

  @scripts [LagrangeMedia.Scripts.Gemini, LagrangeMedia.Scripts.OpenAI]

  @moduletag subject: "model-access/FR-058/S1/real-providers-send-no-tenant"

  test "every routed real provider has a script here" do
    real = Media.providers() -- [LagrangeMedia.Providers.Fake]
    assert real -- Enum.map(@scripts, & &1.provider()) == []
  end

  for script <- @scripts do
    @script script
    @tag subject: "model-access/FR-058/S1/each-script-sends-no-tenant"
    test "#{inspect(script)} sends no tenant or run id" do
      test = self()
      tenant_id = Ash.UUID.generate()
      run_id = Ash.UUID.generate()
      opts = @script.opts(:succeed)

      recording = fn req_options ->
        send(test, {:sent, Keyword.drop(req_options, [:plug])})
        @script.http(req_options)
      end

      request = Map.merge(@script.request(), %{tenant_id: tenant_id, run_id: run_id})

      assert {:ok, _submitted} =
               @script.provider().submit(request, Keyword.put(opts, :http, recording))

      assert_received {:sent, sent}
      text = inspect(sent, limit: :infinity, printable_limit: :infinity)
      refute text =~ tenant_id
      refute text =~ run_id
    end
  end
end
