"""What a `--check` proved, as JSON lines in LAGRANGE_CHECK_REPORT (deployment/FR-197).

A check runs under the play's ignore_errors, because a task can fail only since an earlier
one did not really run. An assert or a fail counts when it really evaluated and nothing
earlier in its role, on its host, would have changed. Every other ignored failure is
unproven. A line names a host, a role and a task, and quotes no result.
"""

import json
import os

from ansible.plugins.callback import CallbackBase

VERDICT_ACTIONS = {"ansible.builtin.assert", "assert", "ansible.builtin.fail", "fail"}
ASSERT_ACTIONS = {"ansible.builtin.assert", "assert"}
UNEVALUATED = ("The conditional check", "The task includes an option")


def _evaluated(action, result):
    if "censored" in result:
        return False
    items = result.get("results")
    if items:
        return any(_evaluated(action, item) for item in items if item.get("failed"))
    if action in ASSERT_ACTIONS:
        return result.get("evaluated_to") is False
    return not str(result.get("msg", "")).startswith(UNEVALUATED)


class CallbackModule(CallbackBase):
    CALLBACK_VERSION = 2.0
    CALLBACK_TYPE = "notification"
    CALLBACK_NAME = "lagrange_check"
    CALLBACK_NEEDS_ENABLED = True

    def __init__(self):
        super().__init__()
        self._disturbed = set()

    def _where(self, result):
        role = result._task._role
        return result._host.get_name(), role.get_name() if role else ""

    def _write(self, **line):
        with open(os.environ["LAGRANGE_CHECK_REPORT"], "a", encoding="utf-8") as report:
            report.write(json.dumps(line) + "\n")

    def _task_line(self, result, verdict):
        host, role = self._where(result)
        self._write(kind="task", verdict=verdict, host=host, role=role, task=result._task.name)

    def v2_runner_on_ok(self, result):
        if result._result.get("changed"):
            self._disturbed.add(self._where(result))
        message = result._result.get("msg")
        if isinstance(message, dict) and "lagrange_env_changes" in message:
            self._write(
                kind="env",
                product=message["lagrange_product"],
                host=result._host.get_name(),
                changes=message["lagrange_env_changes"],
            )

    def v2_runner_on_skipped(self, result):
        if "check mode" in str(result._result.get("msg", "")):
            self._disturbed.add(self._where(result))

    def v2_runner_on_failed(self, result, ignore_errors=False):
        where = self._where(result)
        if not ignore_errors:
            self._task_line(result, "refused")
            return
        action = result._task.action
        if action in VERDICT_ACTIONS and where not in self._disturbed and _evaluated(action, result._result):
            self._task_line(result, "failed")
            return
        self._disturbed.add(where)
        self._task_line(result, "unproven")
