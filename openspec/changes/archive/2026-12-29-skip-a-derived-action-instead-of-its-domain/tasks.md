## 1. Already on main

- [x] 1.1 On main since ce3159cde7: `config :lagrange_test_kit, LagrangeTestKit, domain_skip:` names `{resource, action}` pairs and the mount passes them as the domain suite's `skip:` (`packages/lagrange_test_kit/lib/lagrange_test_kit/mounted.ex:96`); `lagrange_model_access` and `lagrange_observability` use it. The domains still dropped whole return in `make-the-derived-suites-pass-the-domains-the-platform-drops`. {no-behavior: a record of landed work; no code changes here}
