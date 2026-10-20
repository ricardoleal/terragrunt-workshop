# 5. Orchestration

**Time:** 20 minutes

> **Optional chapter.** If the room is behind schedule, run steps 1–4 live
> and skip the filtering exercise.

## Goal

Run commands across every unit at once, in dependency order, and then
target just the part of the repository you care about.

## Why it matters

Four units is a demo. Real repositories have dozens or hundreds. The value
of Terragrunt is not that it saves you typing `terragrunt apply` in a
directory — it is that it knows the whole graph.

## Do this

### 1. Ask Terragrunt what it can see

From `live/`:

```bash
terragrunt find
```

```bash
terragrunt dag graph
```

`find` lists units. `dag graph` emits the dependency graph in Graphviz
format. Pipe it into `dot` if you have Graphviz installed:

```bash
terragrunt dag graph | dot -Tsvg > /tmp/graph.svg
```

### 2. Plan everything

```bash
terragrunt run --all --non-interactive -- plan
```

Read the `Run Summary` at the bottom. Then notice the order: `hello`
before `app`, in every environment.

`--non-interactive` matters here. When `run --all` finds units outside the
current directory that your units depend on, Terragrunt asks whether to
include them. In a workshop, that prompt looks like a hang.

### 3. Apply everything

```bash
terragrunt run --all --non-interactive -- apply
```

Two things to know:

- Terragrunt adds `-auto-approve` for you during `run --all apply`. There
  is no single prompt to answer when four Terraform runs happen in
  parallel.
- Execution is parallel, but the graph is respected. `app` never starts
  before the `hello` it depends on.

### 4. Run several commands per unit

```bash
terragrunt run --all --non-interactive -- output
```

Use `--` to separate Terragrunt flags from Terraform flags:

```bash
terragrunt run --all --non-interactive -- plan -no-color
```

### 5. Target part of the repository

Filter by path:

```bash
terragrunt run --all --non-interactive --filter 'prod/**' -- plan
```

Filter by unit name:

```bash
terragrunt run --all --non-interactive --filter 'app' -- plan
```

Combine and negate:

```bash
terragrunt run --all --non-interactive --filter './dev/** | !name=app' -- plan
```

Filter by what changed in git (very useful in CI):

```bash
terragrunt run --all --non-interactive --filter '[main...HEAD]' -- plan
```

You do not need to memorise this syntax. It is in the
[cheat sheet](cheat-sheet.md), and `terragrunt find --filter '...'` is a
safe way to preview what a filter matches before you apply anything.

### 6. Understand what `run --all` costs

```bash
terragrunt run --all --non-interactive --parallelism 1 -- plan
```

`--parallelism` caps how many units run at once. The default is aggressive
and correct for most repositories; it is the first knob to turn when a
provider rate-limits you.

### 7. Destroy in reverse

```bash
terragrunt run --all --non-interactive -- destroy
```

Dependents are destroyed before their dependencies. Do not run this yet if
you are continuing to chapter 6 — it is more useful there.

## You should see

```bash
$ terragrunt find
dev/app
dev/hello
prod/app
prod/hello
```

```bash
$ terragrunt dag graph
digraph {
	"dev/app" ;
	"dev/app" -> "dev/hello";
	"dev/hello" ;
	"prod/app" ;
	"prod/app" -> "prod/hello";
	"prod/hello" ;
}
```

The filter preview:

```bash
$ terragrunt run --all --non-interactive --filter 'prod/**' -- plan
INFO[0000] The following units will be run, starting with dependencies and then their dependents:
╰── prod/hello
    ╰── prod/app
❯❯ Run Summary  2 units  285ms
   Succeeded    2
```

## The commands you will actually use

| Command                                           | What it does                                           |
| ------------------------------------------------- | ------------------------------------------------------ |
| `terragrunt run --all -- plan`                    | Plan every unit, in graph order                        |
| `terragrunt run --all -- apply`                   | Apply every unit, in graph order                       |
| `terragrunt run --all -- destroy`                 | Destroy every unit, in reverse graph order             |
| `terragrunt run --all --filter '<query>' -- plan` | Plan a subset                                          |
| `terragrunt run --graph -- plan`                  | Run on this unit **and everything that depends on it** |
| `terragrunt find`                                 | List units                                             |
| `terragrunt list`                                 | List units and stacks                                  |
| `terragrunt dag graph`                            | Dependency graph as DOT                                |
| `terragrunt render`                               | Merged config for one unit, no infrastructure touched  |

`run --graph` is the underrated one: after changing a shared module, it
answers "what could this break?" rather than "what is in this folder?".

## If it breaks

| Symptom                                                    | Fix                                                                                                       |
| ---------------------------------------------------------- | --------------------------------------------------------------------------------------------------------- |
| It hangs after `The following units will be run`           | Add `--non-interactive`.                                                                                  |
| `run --all` plans only some units                          | You are in a subdirectory. `cd live` and try again; `find` shows what Terragrunt sees from where you are. |
| A dependency is applied twice, or in the wrong order       | The `dependency` block is missing or points somewhere unexpected. `terragrunt dag graph` shows the truth. |
| Everything runs in parallel and a provider rate-limits you | Add `--parallelism 1` (or `2`) to confirm, then raise it.                                                 |
| `--filter` matches nothing                                 | Quote the filter. Your shell will happily expand `*` and `**` before Terragrunt sees them.                |

Next: [Backends](06-backends.md).
