#!/usr/bin/env python3
"""Renders every task and template a Molecule scenario converges, with Ansible's own templar.

    uvx --from ansible-core==VERSION python render-roles.py SCENARIO_DIR ROLES_PATH

`mix host.scenarios render` runs it (`testing/FR-1004`). It builds the vars the scenario gives
Ansible (the inventory in `molecule.yml`, the scenario's `vars/` files, the vars the converge
plays set, each role's defaults and vars) and walks the converge playbook. A task whose `when`
is false is skipped; every other string of a task, and every template it names, renders with
undefined names failing. A name a task sets through `register` or `set_fact`, a host fact, and
a loop variable inside its loop render as a placeholder, and a condition testing one is not
evaluated further. A name `provisioner.lagrange_render_unbound` in `molecule.yml` lists, with a
reason, renders as a placeholder too.

Prints one JSON object a line and exits 0:
    {"kind": "undefined", "file": PATH, "line": N, "name": NAME}
    {"kind": "listed", "name": NAME, "reason": REASON}
    {"kind": "unfollowed", "file": PATH, "line": N, "what": TEXT}
"""

import json
import os
import re
import sys

from ansible.errors import AnsibleUndefinedVariable
from ansible.parsing.dataloader import DataLoader
from ansible.parsing.splitter import parse_kv
from ansible.template import Templar
from jinja2 import meta

# Task keywords: every other key of a task names its module.
KEYWORDS = {
    "action", "any_errors_fatal", "args", "async", "become", "become_exe", "become_flags",
    "become_method", "become_user", "changed_when", "check_mode", "collections", "connection",
    "debugger", "delay", "delegate_facts", "delegate_to", "diff", "environment", "failed_when",
    "ignore_errors", "ignore_unreachable", "local_action", "loop", "loop_control",
    "module_defaults", "name", "no_log", "notify", "poll", "port", "register", "remote_user",
    "retries", "run_once", "tags", "throttle", "timeout", "until", "vars", "when", "listen",
    "block", "rescue", "always",
}
# Keywords never rendered here: a name, a condition rendered on its own, or structure.
UNRENDERED = {
    "name", "when", "register", "tags", "notify", "listen", "loop_control", "vars", "block",
    "rescue", "always", "changed_when", "failed_when", "until", "loop",
}
# The names Ansible sets on the host at run time.
MAGIC = {
    "hostvars", "groups", "group_names", "inventory_hostname", "inventory_hostname_short",
    "play_hosts", "inventory_dir", "inventory_file", "playbook_dir", "role_path", "role_name",
    "ansible_facts", "environment",
}


def bare(name):
    return name.split(".")[-1]


class Placeholder:
    """A value Ansible only knows at run time: it renders, and every use of it renders."""

    __UNSAFE__ = True

    def __getattr__(self, name):
        if name.startswith("__"):
            raise AttributeError(name)
        return self

    def __getitem__(self, key):
        return self

    def __call__(self, *args, **kwargs):
        return self

    def __iter__(self):
        return iter(())

    def __len__(self):
        return 0

    def __bool__(self):
        return True

    def __contains__(self, item):
        return False

    def __str__(self):
        return "placeholder"

    __repr__ = __str__

    def __eq__(self, other):
        return self is other

    def __hash__(self):
        return 0

    def __lt__(self, other):
        return False

    __le__ = __gt__ = __ge__ = __lt__

    def __add__(self, other):
        return self

    __radd__ = __sub__ = __rsub__ = __mul__ = __rmul__ = __truediv__ = __mod__ = __add__

    def __int__(self):
        return 0

    def __float__(self):
        return 0.0


PLACEHOLDER = Placeholder()

# A value that is one Jinja expression and nothing else.
SINGLE = re.compile(r"^\s*\{\{((?:(?!\{\{|\}\}).)*)\}\}\s*$", re.S)


def runtime_name(name):
    return name in MAGIC or name.startswith("ansible_")


class Scope(dict):
    """Vars as a task sees them: a host fact or magic name is always there, as a placeholder."""

    def __missing__(self, key):
        if runtime_name(key):
            return PLACEHOLDER
        raise KeyError(key)

    def __contains__(self, key):
        return dict.__contains__(self, key) or runtime_name(key)

    def get(self, key, default=None):
        return self[key] if key in self else default


def undefined_name(message):
    for pattern in (r"'([A-Za-z_]\w*)' is undefined", r"has no attribute '([A-Za-z_]\w*)'"):
        match = re.search(pattern, message)
        if match:
            return match.group(1)
    return None


class Walk:
    def __init__(self, scenario, roles_path):
        self.scenario = scenario
        self.roles_path = roles_path + [os.path.join(scenario, "roles")]
        self.loader = DataLoader()
        self.loader.set_basedir(scenario)
        self.templar = Templar(loader=self.loader)
        env = self.templar.environment.globals
        env["lookup"] = self.lookup
        env["query"] = env["q"] = lambda *args, **kwargs: [PLACEHOLDER]
        self.findings = []
        self.seen = set()
        self.runtime = set()
        self.exposed = {}
        self.parsed = {}
        molecule = self.load(os.path.join(scenario, "molecule.yml")) or {}
        provisioner = molecule.get("provisioner") or {}
        self.unbound = dict(provisioner.get("lagrange_render_unbound") or {})
        self.base = self.inventory(provisioner.get("inventory") or {})
        for path in sorted(self.files(os.path.join(scenario, "vars"))):
            self.base.update(self.load(path) or {})
        playbooks = provisioner.get("playbooks") or {}
        self.converge = os.path.join(scenario, playbooks.get("converge", "converge.yml"))

    # The vars

    def load(self, path):
        if not os.path.isfile(path):
            return None
        return self.loader.load_from_file(path)

    def files(self, folder):
        if not os.path.isdir(folder):
            return []
        return [
            os.path.join(folder, name)
            for name in os.listdir(folder)
            if name.endswith((".yml", ".yaml"))
        ]

    def inventory(self, inventory):
        found = {}

        def group(tree):
            if not isinstance(tree, dict):
                return
            found.update(tree.get("vars") or {})
            for host in (tree.get("hosts") or {}).values():
                found.update(host or {})
            for child in (tree.get("children") or {}).values():
                group(child)

        for tree in (inventory.get("hosts") or {}).values():
            group(tree)
        for key in ("group_vars", "host_vars"):
            for values in (inventory.get(key) or {}).values():
                found.update(values or {})
        return found

    def role_vars(self, role, kind, name="main"):
        values = {}
        folder = os.path.join(role, kind)
        for candidate in (name + ".yml", name + ".yaml", name):
            path = os.path.join(folder, candidate)
            if os.path.isdir(path):
                for file in sorted(self.files(path)):
                    values.update(self.load(file) or {})
                return values
            if os.path.isfile(path):
                return dict(self.load(path) or {})
        return values

    def scope(self, scope, bound=()):
        values = Scope(self.exposed)
        values.update(scope)
        for name in self.runtime:
            values[name] = PLACEHOLDER
        for name in self.unbound:
            values[name] = PLACEHOLDER
        for name in bound:
            values[name] = PLACEHOLDER
        values.setdefault("omit", "__omit_place_holder__")
        self.derive(values)
        return values

    def derive(self, values):
        """A var that is one expression over a run-time value is a run-time value too.

        Ansible renders `x: "{{ registered }}"` to the registered dict, while a placeholder
        rendered as text would lose its attributes. Only an expression whose every name is
        bound counts, so an undefined name beside the run-time one is still reported.
        """
        known = self.templar.environment.globals
        changed = True
        while changed:
            changed = False
            for key, value in list(dict.items(values)):
                if not isinstance(value, str):
                    continue
                match = SINGLE.match(value)
                if not match:
                    continue
                names = self.names_cached(match.group(1))
                if names and all(name in values or name in known for name in names) and any(
                    isinstance(values.get(name), Placeholder) for name in names
                ):
                    values[key] = PLACEHOLDER
                    changed = True

    def names_cached(self, expression):
        if expression not in self.parsed:
            self.parsed[expression] = self.names(expression)
        return self.parsed[expression]

    # Rendering

    def lookup(self, name, *terms, **kwargs):
        for term in terms:
            str(term)
        if bare(name) == "env" and terms:
            return os.environ.get(str(terms[0]), kwargs.get("default", ""))
        return PLACEHOLDER

    def report(self, error, where, text=None, scope=None):
        name = undefined_name(str(error))
        if name is None or name in self.unbound:
            return
        file, line = where
        if text is not None:
            # The line naming it, else the first naming a var whose value names it.
            users = [name] + [
                key for key, value in (scope or {}).items()
                if isinstance(value, str) and re.search(r"\b%s\b" % re.escape(name), value)
            ]
            rows = list(enumerate(text.splitlines(), 1))
            line = next(
                (n for user in users for n, row in rows if re.search(r"\b%s\b" % re.escape(user), row)),
                line,
            )
        finding = {"kind": "undefined", "file": os.path.realpath(file), "line": line, "name": name}
        if finding not in self.findings:
            self.findings.append(finding)

    def render(self, value, scope, where):
        self.templar.available_variables = scope
        try:
            return self.templar.template(value)
        except AnsibleUndefinedVariable as error:
            self.report(error, where)
        except Exception:
            # Not a name: a filter, test or lookup this interpreter lacks.
            pass
        return PLACEHOLDER

    def names(self, expression):
        # Parsing compiles, and compiling looks up each filter and test this interpreter may lack.
        try:
            return meta.find_undeclared_variables(
                self.templar.environment.parse("{{ (%s) }}" % expression)
            )
        except Exception:
            return set()

    def holds(self, conditions, scope, where):
        """False when a condition is false for the scenario's vars; true when it is unknown."""
        if conditions is None:
            return True
        if not isinstance(conditions, list):
            conditions = [conditions]
        for condition in conditions:
            if isinstance(condition, bool):
                if not condition:
                    return False
                continue
            expression = str(condition).strip()
            if expression.startswith("{{") and expression.endswith("}}"):
                expression = expression[2:-2].strip()
            if any(isinstance(scope.get(name), Placeholder) for name in self.names(expression)):
                continue
            self.templar.available_variables = scope
            try:
                result = self.templar.template(
                    "{%% if %s %%}True{%% else %%}False{%% endif %%}" % expression
                )
            except AnsibleUndefinedVariable as error:
                self.report(error, where)
                continue
            except Exception:
                continue
            if result is False or result == "False":
                return False
        return True

    # The walk

    def where(self, node, file):
        pos = getattr(node, "ansible_pos", None)
        return (pos[0], pos[1]) if pos else (file, 1)

    def playbook(self, path, scope):
        plays = self.load(path) or []
        for play in plays:
            if not isinstance(play, dict):
                continue
            imported = next((play[k] for k in play if bare(k) == "import_playbook"), None)
            if imported is not None:
                target = self.render(imported, self.scope(scope), self.where(play, path))
                if isinstance(target, str):
                    self.playbook(os.path.join(os.path.dirname(path), target), scope)
                continue
            self.play(play, path, scope)

    def play(self, play, path, scope):
        scope = dict(scope)
        scope.update(play.get("vars") or {})
        for file in play.get("vars_files") or []:
            target = self.render(file, self.scope(scope), self.where(play, path))
            if isinstance(target, str):
                target = os.path.join(os.path.dirname(path), target)
                if os.path.isfile(target):
                    scope.update(self.load(target) or {})
                else:
                    self.unfollowed(self.where(play, path), "vars_files %s, which is missing" % target)
        scope["playbook_dir"] = os.path.dirname(path)
        context = {"file": path, "role": None, "bound": frozenset()}
        # Ansible loads the defaults and vars of the play's roles before its pre_tasks.
        for entry in play.get("roles") or []:
            name = (entry.get("role") or entry.get("name")) if isinstance(entry, dict) else entry
            self.preload(name, set())
        self.tasks(play.get("pre_tasks") or [], scope, context)
        for entry in play.get("roles") or []:
            if isinstance(entry, dict):
                name = entry.get("role") or entry.get("name")
                params = {k: v for k, v in entry.items() if k not in ("role", "name", "vars", "when", "tags")}
                params.update(entry.get("vars") or {})
                if not self.holds(entry.get("when"), self.scope({**scope, **params}), self.where(entry, path)):
                    continue
            else:
                name, params = entry, {}
            self.role(name, {**scope, **params}, context, self.where(entry, path))
        for section in ("tasks", "post_tasks", "handlers"):
            self.tasks(play.get(section) or [], scope, context)

    def preload(self, name, seen):
        role = self.find_role(name) if isinstance(name, str) and "{{" not in name else None
        if role is None or role in seen:
            return
        seen.add(role)
        meta_file = self.load(os.path.join(role, "meta", "main.yml")) or {}
        for dependency in meta_file.get("dependencies") or []:
            if isinstance(dependency, dict):
                dependency = dependency.get("role") or dependency.get("name")
            self.preload(dependency, seen)
        self.exposed.update(self.role_vars(role, "defaults"))
        self.exposed.update(self.role_vars(role, "vars"))

    def find_role(self, name):
        for root in self.roles_path:
            path = os.path.join(root, name)
            if os.path.isdir(path):
                return path
        return None

    def role(self, name, scope, context, where, tasks_from="main", bound=None):
        bound = context["bound"] if bound is None else bound
        name = self.render(name, self.scope(scope, bound), where)
        if not isinstance(name, str) or "{{" in name:
            self.unfollowed(where, "a role named by a template")
            return
        tasks_from = self.render(tasks_from, self.scope(scope, bound), where)
        if not isinstance(tasks_from, str):
            self.unfollowed(where, "tasks_from named by a template")
            return
        role = self.find_role(name)
        if role is None:
            # A collection's role: not this tree's to render.
            return
        meta_file = self.load(os.path.join(role, "meta", "main.yml")) or {}
        for dependency in meta_file.get("dependencies") or []:
            if isinstance(dependency, dict):
                params = {k: v for k, v in dependency.items() if k not in ("role", "name", "vars")}
                params.update(dependency.get("vars") or {})
                self.role(dependency.get("role") or dependency.get("name"), {**scope, **params}, context, where)
            else:
                self.role(dependency, scope, context, where)
        defaults = self.role_vars(role, "defaults")
        own = self.role_vars(role, "vars")
        self.exposed.update(defaults)
        self.exposed.update(own)
        inner = dict(defaults)
        inner.update(scope)
        inner.update(own)
        inner["role_path"] = role
        inner["role_name"] = name
        inner_context = {"file": None, "role": role, "bound": bound}
        for kind, entry in (("tasks", tasks_from), ("handlers", "main")):
            file = self.task_file(role, kind, entry)
            if file:
                self.tasks_file(file, inner, inner_context)

    def task_file(self, role, kind, entry):
        for candidate in (entry, entry + ".yml", entry + ".yaml"):
            path = os.path.join(role, kind, candidate)
            if os.path.isfile(path):
                return path
        return None

    def tasks_file(self, path, scope, context):
        key = (os.path.realpath(path), context["bound"])
        if key in self.seen:
            return
        self.seen.add(key)
        tasks = self.load(path) or []
        if isinstance(tasks, list):
            self.tasks(tasks, scope, {**context, "file": path})

    def unfollowed(self, where, what):
        finding = {"kind": "unfollowed", "file": os.path.realpath(where[0]), "line": where[1], "what": what}
        if finding not in self.findings:
            self.findings.append(finding)

    def tasks(self, tasks, scope, context):
        for task in tasks:
            if isinstance(task, dict):
                self.task(task, scope, context)

    def task(self, task, scope, context):
        where = self.where(task, context["file"])
        local = dict(scope)
        local.update(task.get("vars") or {})
        bound = set(context["bound"])

        if "loop" in task or any(key.startswith("with_") for key in task):
            looped = task.get("loop", next((task[k] for k in task if k.startswith("with_")), None))
            self.render(looped, self.scope(local, bound), where)
            control = task.get("loop_control") or {}
            bound.update({control.get("loop_var", "item"), "ansible_loop"})
            if control.get("index_var"):
                bound.add(control["index_var"])
            if control.get("label"):
                self.render(control["label"], self.scope(local, bound), where)
        bound = frozenset(bound)

        if not self.holds(task.get("when"), self.scope(local, bound), where):
            # A skipped task still registers its result, marked skipped.
            if task.get("register"):
                self.runtime.add(task["register"])
            return

        if "block" in task:
            inner = {**context, "bound": bound}
            for section in ("block", "rescue", "always"):
                self.tasks(task.get(section) or [], local, inner)
            return

        register = task.get("register")
        modules = [key for key in task if key not in KEYWORDS and not key.startswith("with_")]
        module = modules[0] if modules else None
        action = bare(module) if module else None
        args = task.get(module) if module else None

        for key, value in task.items():
            if key not in UNRENDERED and key != module and not key.startswith("with_"):
                self.render(value, self.scope(local, bound), where)

        after = bound | {register} if register else bound
        for key in ("changed_when", "failed_when", "until"):
            if key in task:
                self.holds(task[key], self.scope(local, after), where)

        if action in ("include_tasks", "import_tasks"):
            file = args.get("file") if isinstance(args, dict) else args
            target = self.render(file, self.scope(local, bound), where)
            path = self.included(target, context)
            if path:
                self.tasks_file(path, local, {**context, "bound": bound})
            else:
                self.unfollowed(where, "%s %s" % (action, file))
        elif action in ("include_role", "import_role"):
            args = args if isinstance(args, dict) else parse_kv(args or "")
            self.role(args.get("name"), local, context, where, args.get("tasks_from", "main"), bound)
        elif action == "set_fact":
            values = args if isinstance(args, dict) else parse_kv(args or "")
            self.render(values, self.scope(local, bound), where)
            self.runtime.update(key for key in values if key != "cacheable" and "{{" not in key)
            for key in values:
                if "{{" in key:
                    self.unfollowed(where, "set_fact of the names %s renders to" % key)
        elif module is not None:
            if isinstance(args, str) and "=" in args and action != "shell" and action != "command":
                args = parse_kv(args)
            rendered = self.render(args, self.scope(local, bound), where)
            if action == "template" and isinstance(rendered, dict):
                self.template(rendered.get("src"), local, bound, context, where)

        if register:
            self.runtime.add(register)

    def included(self, target, context):
        if not isinstance(target, str) or "{{" in target:
            return None
        folders = []
        if context["file"]:
            folders.append(os.path.dirname(context["file"]))
        if context["role"]:
            folders.append(os.path.join(context["role"], "tasks"))
        for folder in folders:
            path = os.path.join(folder, target)
            if os.path.isfile(path):
                return path
        return None

    def template(self, src, scope, bound, context, where):
        if not isinstance(src, str):
            return
        folders = []
        if context["role"]:
            folders.append(os.path.join(context["role"], "templates"))
        if context["file"]:
            folders += [os.path.join(os.path.dirname(context["file"]), "templates"), os.path.dirname(context["file"])]
        path = next((os.path.join(f, src) for f in folders if os.path.isfile(os.path.join(f, src))), None)
        if path is None:
            return
        with open(path, encoding="utf-8") as handle:
            text = handle.read()
        values = self.scope(scope, bound)
        self.templar.available_variables = values
        try:
            with self.templar.set_temporary_context(searchpath=[os.path.dirname(path)] + folders):
                self.templar.do_template(text, preserve_trailing_newlines=True, escape_backslashes=False)
        except AnsibleUndefinedVariable as error:
            self.report(error, (path, 1), text, values)
        except Exception:
            pass

    def run(self):
        self.playbook(self.converge, self.base)
        for name, reason in sorted(self.unbound.items()):
            print(json.dumps({"kind": "listed", "name": str(name), "reason": str(reason)}))
        for finding in self.findings:
            print(json.dumps(finding))


def main(argv):
    if len(argv) != 3:
        print("usage: render-roles.py SCENARIO_DIR ROLES_PATH", file=sys.stderr)
        return 2
    Walk(os.path.abspath(argv[1]), [p for p in argv[2].split(":") if p]).run()
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
