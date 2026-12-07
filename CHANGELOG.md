# Changelog

## Unreleased

- `VisitorSignIn.Provider`, the behaviour every sign-in provider implements:
  `start/2` and `finish/2`.
- `VisitorSignIn.ProviderCase`, the contract suite a provider passes: an
  answer used twice, past its time or altered is refused.
