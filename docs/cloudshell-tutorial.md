# Terragrunt Workshop

<walkthrough-tutorial-duration duration="120"></walkthrough-tutorial-duration>

Two hours, six chapters, four units. You start with duplicated Terraform and
finish with one shared configuration file that owns the backend, the
providers, and the version pins.

**No cloud account is needed.** Every lab uses the `hashicorp/random`
provider, so nothing is created outside this machine.

This panel is the short version: the commands for each step, in order. Each
step opens the full chapter in the editor, which has the explanations, the
diffs, and the exercises.

## 1. Install the tools (5 min)

```sh
make bootstrap
make check
```

Two `ok` lines means you are ready. `make bootstrap` is safe to re-run.

<walkthrough-editor-open-file filePath="docs/01-setup.md">Open chapter 1 — Setup</walkthrough-editor-open-file>

## 2. See the problem (10 min)

Two root modules that were copied from each other. Diff them:

```sh
cd "$(git rev-parse --show-toplevel)"
diff -u baseline/dev/main.tf baseline/prod/main.tf
```

Then deploy both, exactly as a team would have done the first time:

```sh
cd "$(git rev-parse --show-toplevel)/baseline/dev"
terraform init
terraform apply -auto-approve
```

```sh
cd "$(git rev-parse --show-toplevel)/baseline/prod"
terraform init
terraform apply -auto-approve
```

The diff is two lines today. The point is that nobody notices when it
becomes five.

<walkthrough-editor-open-file filePath="docs/00-the-problem.md">Open chapter 0 — The problem</walkthrough-editor-open-file>

## 3. Your first unit (17 min)

Write `live/dev/hello/terragrunt.hcl` as the chapter shows, then:

```sh
cd "$(git rev-parse --show-toplevel)/live/dev/hello"
terragrunt init
terragrunt apply -auto-approve
terragrunt output -raw name
ls
```

`ls` is the interesting command here: there is no `terraform.tfstate` next to
the unit. That missing state is what the next chapter fixes.

<walkthrough-editor-open-file filePath="docs/02-first-unit.md">Open chapter 2 — Your first unit</walkthrough-editor-open-file>

## 4. DRY with includes (20 min)

`root.hcl` now owns the backend, the providers, the versions, and the shared
inputs, so the two environment units are identical:

```sh
cd "$(git rev-parse --show-toplevel)"
diff -u live/dev/hello/terragrunt.hcl live/prod/hello/terragrunt.hcl
```

No output from `diff` is the goal. Then apply both units:

```sh
cd "$(git rev-parse --show-toplevel)/live/dev/hello" && terragrunt apply -auto-approve
cd "$(git rev-parse --show-toplevel)/live/prod/hello" && terragrunt apply -auto-approve
```

<walkthrough-editor-open-file filePath="docs/03-dry-with-includes.md">Open chapter 3 — DRY with includes</walkthrough-editor-open-file>

## 5. Dependencies (20 min)

`app` reads `hello`'s output. Terragrunt runs the dependency first, and
`mock_outputs` keeps `plan` working before `hello` has ever been applied:

```sh
cd "$(git rev-parse --show-toplevel)/live"
terragrunt run --all --non-interactive -- plan
terragrunt run --all --non-interactive -- apply
terragrunt output --working-dir dev/app
```

<walkthrough-editor-open-file filePath="docs/04-dependencies.md">Open chapter 4 — Dependencies</walkthrough-editor-open-file>

## 6. Orchestration (20 min, optional)

```sh
cd "$(git rev-parse --show-toplevel)/live"
terragrunt find
terragrunt dag graph
terragrunt run --all --non-interactive -- plan
```

`find` lists the units, `dag graph` prints the dependency graph as DOT, and
`run --all` executes in that order. The chapter also covers `--filter`.

<walkthrough-editor-open-file filePath="docs/05-orchestration.md">Open chapter 5 — Orchestration</walkthrough-editor-open-file>

## 7. Backends and clean-up (15 min, optional)

Chapter 6 swaps the local backend for S3 in a single block. The lab stays
local; this is the production conversation.

When you are done, remove everything the workshop created:

```sh
cd "$(git rev-parse --show-toplevel)/live"
terragrunt run --all --non-interactive -- destroy
```

```sh
cd "$(git rev-parse --show-toplevel)"
make clean
```

<walkthrough-editor-open-file filePath="docs/06-backends.md">Open chapter 6 — Backends</walkthrough-editor-open-file>

## Wrap-up

<walkthrough-conclusion-trophy></walkthrough-conclusion-trophy>

You now have four units, two environments, one `root.hcl`, and one state file
per unit. That is the whole production pattern; everything else is
increments.

Keep the cheat sheet open:

<walkthrough-editor-open-file filePath="docs/cheat-sheet.md">Open the cheat sheet</walkthrough-editor-open-file>

If you fall behind at any point, `make solution CH=03` (or `02`, `04`, `05`)
restores `live/` to the end of that chapter.

<walkthrough-editor-open-file filePath="docs/troubleshooting.md">Open the troubleshooting guide</walkthrough-editor-open-file>
