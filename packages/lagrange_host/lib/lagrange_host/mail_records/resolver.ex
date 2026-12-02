defmodule LagrangeHost.MailRecords.Resolver do
  @moduledoc "The DNS answers `LagrangeHost.MailRecords` checks against (`deployment/FR-365`)."

  @doc "The answers for `name`: TXT strings joined per record, addresses, or PTR names."
  @callback lookup(type :: :txt | :a | :aaaa | :ptr, name :: String.t()) :: [String.t()]
end
