## 1. Platform

- [x] 1.1 Record today's route table, add the options, and derive `otp_app` in `shell_pipelines()`; verify `web-shell/FR-411/S1`, `S2` and `S3`; oracle: a sign-in works through the override layout.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/router.ex -- `except:` ignored, every route group mounted
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/router_options_test.exs -- "a group left out answers not found, and the rest still answer"

## 2. Reelsberry

- [x] 2.1 Take the pin, pass its layouts and overrides, and leave out what it doesn't use; verify its suite, and open sign-in and the kept pages in a browser in both themes. {no-behavior: moved to adopt-finished-platform-changes-in-the-products}
