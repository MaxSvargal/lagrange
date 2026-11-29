defmodule KitTest.S3 do
  @moduledoc "Signed S3 requests to the store a set of `LAGRANGE_OBJECTS_*` variables names, every header signed."

  @doc """
  Sends `method` to `path` (`/bucket/key`) with `headers` (lower-case names) and
  `body`; returns `{status, headers, body}`, header names lower-case.
  """
  @spec request(map(), atom(), String.t(), [{String.t(), String.t()}], binary()) ::
          {pos_integer(), %{String.t() => String.t()}, binary()}
  def request(vars, method, path, headers \\ [], body \\ "") do
    {:ok, _} = Application.ensure_all_started([:inets])
    uri = URI.parse(vars["LAGRANGE_OBJECTS_ENDPOINT"])
    host = "#{uri.host}:#{uri.port}"
    now = DateTime.utc_now()
    stamp = Calendar.strftime(now, "%Y%m%dT%H%M%SZ")
    day = Calendar.strftime(now, "%Y%m%d")
    region = vars["LAGRANGE_OBJECTS_REGION"]
    payload = hex(:crypto.hash(:sha256, body))
    path = "/" <> Enum.map_join(String.split(path, "/", trim: true), "/", &encode/1)

    signed_headers =
      Enum.sort([
        {"host", host},
        {"x-amz-content-sha256", payload},
        {"x-amz-date", stamp} | headers
      ])

    names = Enum.map_join(signed_headers, ";", &elem(&1, 0))

    canonical =
      Enum.join(
        [
          method |> to_string() |> String.upcase(),
          path,
          "",
          Enum.map_join(signed_headers, "", fn {k, v} -> "#{k}:#{String.trim(v)}\n" end),
          names,
          payload
        ],
        "\n"
      )

    scope = "#{day}/#{region}/s3/aws4_request"

    to_sign =
      Enum.join(["AWS4-HMAC-SHA256", stamp, scope, hex(:crypto.hash(:sha256, canonical))], "\n")

    key =
      Enum.reduce(
        [day, region, "s3", "aws4_request"],
        "AWS4" <> vars["LAGRANGE_OBJECTS_SECRET_ACCESS_KEY"],
        &:crypto.mac(:hmac, :sha256, &2, &1)
      )

    authorization =
      "AWS4-HMAC-SHA256 Credential=#{vars["LAGRANGE_OBJECTS_ACCESS_KEY_ID"]}/#{scope}, " <>
        "SignedHeaders=#{names}, Signature=#{hex(:crypto.mac(:hmac, :sha256, key, to_sign))}"

    sent =
      for {k, v} <- [{"authorization", authorization} | signed_headers],
          k != "host",
          do: {String.to_charlist(k), String.to_charlist(v)}

    url = String.to_charlist("#{uri.scheme}://#{host}#{path}")

    request =
      if method in [:get, :head, :delete],
        do: {url, sent},
        else: {url, sent, ~c"application/octet-stream", body}

    {:ok, {{_, status, _}, response_headers, response}} =
      :httpc.request(method, request, [timeout: 10_000], body_format: :binary)

    {status,
     Map.new(response_headers, fn {k, v} -> {String.downcase(to_string(k)), to_string(v)} end),
     response}
  end

  defp encode(text), do: URI.encode(text, &URI.char_unreserved?/1)
  defp hex(binary), do: Base.encode16(binary, case: :lower)
end
