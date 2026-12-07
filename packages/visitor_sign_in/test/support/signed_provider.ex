defmodule VisitorSignIn.Test.SignedProvider do
  @moduledoc "A provider whose answer is an HMAC-signed subject, for the contract suite (`accounts/FR-097`)."
  @behaviour VisitorSignIn.Provider

  alias VisitorSignIn.Store

  @ttl 600

  @impl true
  def start(%{"subject" => subject}, ctx) do
    {:redirect, "https://#{ctx.host}/back?" <> URI.encode_query(answer(subject, ctx))}
  end

  @doc "A valid answer for `subject`."
  def answer(subject, ctx) do
    fields = %{
      "sub" => subject,
      "exp" => to_string(VisitorSignIn.now(ctx) + @ttl),
      "nonce" => Base.encode16(:crypto.strong_rand_bytes(8))
    }

    Map.put(fields, "sig", sign(fields, ctx))
  end

  @impl true
  def finish(%{"sig" => sig} = params, ctx) do
    fields = Map.delete(params, "sig")

    with true <- Plug.Crypto.secure_compare(sig, sign(fields, ctx)) || {:error, :invalid},
         {exp, ""} <- Integer.parse(fields["exp"]),
         true <- exp > VisitorSignIn.now(ctx) || {:error, :expired},
         :ok <-
           if(ctx[:replayable?],
             do: :ok,
             else: Store.claim(ctx.store, :signed, fields["nonce"], exp)
           ) do
      {:ok,
       %{provider: :signed, subject: fields["sub"], email: nil, email_verified?: false, name: nil}}
    else
      {:error, _reason} = refused -> refused
      _malformed -> {:error, :invalid}
    end
  end

  defp sign(fields, ctx) do
    data = fields |> Enum.sort() |> Enum.map_join("\n", fn {k, v} -> "#{k}=#{v}" end)
    Base.encode16(:crypto.mac(:hmac, :sha256, ctx.secret, data), case: :lower)
  end
end
