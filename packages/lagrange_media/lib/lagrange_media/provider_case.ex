defmodule LagrangeMedia.ProviderCase do
  @moduledoc """
  The cases every media provider passes (`model-access/FR-045/S1`): submit,
  status, completion, failure, cancel, webhook verification, a refused
  signature and an undeclared operation. A test module names a script:

      use LagrangeMedia.ProviderCase, script: MyProviderScript

  The script implements this module's callbacks against recorded responses.
  A provider that answers at once (`at_once?/0`) is held to the same cases
  in their synchronous form.
  """
  @moduledoc tier: :internal

  import ExUnit.Assertions

  alias LagrangeMedia.Provider

  @type scenario :: :complete | :fail | :cancel | :webhook

  @callback provider() :: module()
  @callback at_once?() :: boolean()
  @callback request() :: Provider.request()
  @callback undeclared() :: Provider.request()
  @callback opts(scenario()) :: keyword()
  @callback finish(Provider.ref(), :complete | :fail) :: :ok
  @callback webhook(Provider.ref(), :signed | :forged, keyword()) ::
              {binary(), Provider.headers()}

  @cases [
    submit: "submit answers a job or the result",
    complete: "a completed job's result streams",
    fail: "a failed job reports its failure",
    cancel: "cancel ends a running job",
    webhook: "a signed webhook verifies and reports the job's status",
    forged: "a refused signature changes nothing",
    undeclared: "an undeclared operation is refused before it is sent"
  ]

  defmacro __using__(script: script) do
    for {name, title} <- @cases do
      quote do
        @tag provider_case: unquote(name)
        test unquote(title) do
          LagrangeMedia.ProviderCase.run(unquote(script), unquote(name))
        end
      end
    end
  end

  @doc false
  def run(script, :submit) do
    case submit(script, :complete) do
      {:job, ref} -> assert is_binary(ref) and ref != ""
      {:done, result} -> assert is_binary(result.media_type)
    end
  end

  def run(script, :complete) do
    opts = script.opts(:complete)

    result =
      case submit(script, opts) do
        {:job, ref} ->
          assert {:ok, :running} = script.provider().status(ref, opts)
          :ok = script.finish(ref, :complete)
          assert {:ok, {:done, result}} = script.provider().status(ref, opts)
          result

        {:done, result} ->
          result
      end

    assert {:ok, stream} = script.provider().fetch_result(result, opts)
    assert stream |> Enum.to_list() |> IO.iodata_length() > 0
  end

  def run(script, :fail) do
    opts = script.opts(:fail)

    if script.at_once?() do
      assert {:error, _reason} = Provider.submit(script.provider(), script.request(), opts)
    else
      {:job, ref} = submit(script, opts)
      :ok = script.finish(ref, :fail)
      assert {:ok, {:failed, _reason}} = script.provider().status(ref, opts)
    end
  end

  def run(script, :cancel) do
    opts = script.opts(:cancel)

    case submit(script, opts) do
      {:job, ref} ->
        assert :ok = script.provider().cancel(ref, opts)
        assert {:ok, {:failed, :cancelled}} = script.provider().status(ref, opts)

      {:done, _result} ->
        assert {:error, :synchronous} = script.provider().cancel("any", opts)
    end
  end

  def run(script, :webhook) do
    opts = script.opts(:webhook)

    case submit(script, opts) do
      {:job, ref} ->
        :ok = script.finish(ref, :complete)
        {body, headers} = script.webhook(ref, :signed, opts)
        assert :ok = script.provider().verify_webhook(body, headers, opts)

        assert {:ok, %{ref: ^ref, status: {:done, result}}} =
                 script.provider().parse_webhook(Jason.decode!(body), opts)

        assert {:ok, {:done, ^result}} = script.provider().status(ref, opts)

      {:done, _result} ->
        assert {:error, :unverified} = script.provider().verify_webhook("{}", [], opts)
    end
  end

  def run(script, :forged) do
    opts = script.opts(:webhook)

    case submit(script, opts) do
      {:job, ref} ->
        {body, headers} = script.webhook(ref, :forged, opts)
        assert {:error, :unverified} = script.provider().verify_webhook(body, headers, opts)
        assert {:ok, :running} = script.provider().status(ref, opts)

      {:done, _result} ->
        assert {:error, :unverified} =
                 script.provider().verify_webhook("{}", [{"x-signature", "forged"}], opts)
    end
  end

  def run(script, :undeclared) do
    request = script.undeclared()
    refute Provider.offers?(script.provider(), request.modality, request.operation)

    assert {:error, {:unsupported, _modality, _operation}} =
             Provider.submit(script.provider(), request, script.opts(:complete))
  end

  defp submit(script, scenario) when is_atom(scenario), do: submit(script, script.opts(scenario))

  defp submit(script, opts) do
    assert {:ok, answer} = Provider.submit(script.provider(), script.request(), opts)
    answer
  end
end
