## ADDED Requirements

### Requirement: `accounts/FR-103` - the Ecto store's migration compiles only beside its runner

`VisitorSignIn.Store.Ecto.Migration` SHALL be defined only when `Ecto.Migration.Runner` loads, so a compile where another dependency loaded `Ecto.Migration` but `ecto_sql` is off the package's code path leaves it out and prints no undefined-function warning.

#### Scenario: Ecto.Migration loaded without its runner {#accounts/FR-103/S1}
- **GIVEN** a VM with `Ecto.Migration` loaded and no `Ecto.Migration.Runner` on its code path
- **WHEN** `lib/visitor_sign_in/store/ecto.ex` compiles
- **THEN** no "is undefined" warning is printed and `VisitorSignIn.Store.Ecto.Migration` is not defined
