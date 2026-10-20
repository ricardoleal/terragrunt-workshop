# Troubleshooting

Errors this workshop actually produces, in the order you are likely to
hit them. When in doubt, run `terragrunt render` — it shows the
configuration Terragrunt computed, without touching any infrastructure.

---

## Tooling

### `make: command not found`

No `make` on your machine. Every Makefile target has a one-line equivalent:

| Instead of            | Run                                                                                                      |
| --------------------- | -------------------------------------------------------------------------------------------------------- |
| `make check`          | `bash scripts/check.sh`                                                                                  |
| `make clean`          | `find . -name .terragrunt-cache -type d -prune -exec rm -rf {} +` and `find . -name '*.tfstate' -delete` |
| `make solution CH=03` | `rsync -a --delete solutions/03-*/ live/`                                                                |

### `rsync: command not found` when running `make solution`

The Makefile uses `rsync` when it is available and falls back to `cp -R`
otherwise, so you should not see this. If you are running an older copy of
the repository, update it, or restore by hand:

```bash
rm -rf live/dev live/prod live/root.hcl
cp -R solutions/04-dependencies/. live/
```

### `terragrunt: command not found` right after installing

The bootstrap writes `~/.local/bin` to your shell rc, but the shell you ran it
from has already read that file. Either open a new terminal or run:

```bash
export PATH="$HOME/.local/bin:$PATH"
hash -r            # bash
rehash             # zsh
```

`make` targets do not need this: the Makefile puts `~/.local/bin` first for
every recipe.

### `make bootstrap` fails while downloading

It needs outbound HTTPS to `releases.hashicorp.com` and `github.com`. Behind a
proxy:

```bash
export HTTPS_PROXY=http://proxy.example.com:8080
make bootstrap
```

If the network cannot be opened at all, download `terraform` and `terragrunt`
on another machine and copy both binaries into `~/.local/bin`. Everything else
in the workshop works offline after the first `terraform init`.

### `Error: Unsupported Terraform Core version`

You have Terraform < 1.6 and something requires more. Check which binary
actually runs:

```bash
which -a terraform
terraform version
```

### `terragrunt: unknown command "run"`

You have Terragrunt v0.x. This workshop needs v1.0 or newer:

```bash
terragrunt --version
brew upgrade terragrunt
```

---

## Paths and sources

### `Call to function "get_repo_root" failed: no enclosing git repository`

You are not inside a git checkout — usually because you downloaded a ZIP
instead of cloning. Clone it, or replace every
`source = "${get_repo_root()}/modules/..."` with the relative equivalent:

```hcl
# from live/dev/hello
terraform {
  source = "../../../modules/hello"
}
```

The relative form needs exactly the right number of `..` segments. From
`live/<env>/<unit>` it is always three.

### `stat .../modules/hello: no such file or directory`

The `source` path is wrong. Confirm from the unit directory:

```bash
cd live/dev/hello
terragrunt render | grep source
ls "$(terragrunt render | grep -o '/[^"]*modules/hello')"
```

### `Error: Module not installed`

Usually a stale cache after editing `source`. Remove the cache:

```bash
rm -rf .terragrunt-cache
terragrunt init
```

---

## Includes

### `Could not find a file named "root.hcl"`

`find_in_parent_folders` walks *upward* from the unit. Check:

```bash
ls ../../root.hcl        # from live/dev/hello
```

`root.hcl` must be at `live/root.hcl`, and units at `live/<env>/<unit>/`.

### Edits to `root.hcl` have no effect

The cache is stale, or the unit does not include it. Prove it:

```bash
terragrunt render | head -40
```

If the rendered config is missing something you just added, remove
`.terragrunt-cache` for that unit and retry.

### `Duplicate required providers configuration`

You declared `required_providers` in a module **and** `root.hcl` generates
a `versions.tf` with the same provider. Keep exactly one. In this
repository the generated one wins; delete the module's declaration.

### `env` is empty or `local.env` is null

The unit is not two levels below `live/`. `path_relative_to_include()`
returns everything between `root.hcl` and the unit; for
`live/dev/hello/terragrunt.hcl` it returns `dev/hello`, and the first
segment is `dev`. A unit at `live/hello/terragrunt.hcl` would produce
`hello` as the environment.

---

## State and backends

### `Error: Backend configuration changed`

You changed `remote_state` (or added one) and the existing state was
written under the old backend. For the lab, throw the old state away:

```bash
rm -rf live/dev/hello/.terragrunt-cache
```

For real infrastructure, migrate instead:

```bash
terragrunt init -migrate-state
```

### Two environments share a state file

`remote_state` is generating the same path for both. Check that
`root.hcl` uses `get_terragrunt_dir()` (absolute, per unit) and not a
relative path:

```hcl
config = {
  path = "${get_terragrunt_dir()}/terraform.tfstate"   # correct
  # path = "terraform.tfstate"                          # goes into the cache
}
```

A relative path is resolved inside `.terragrunt-cache`, which is wiped
whenever the module changes — your state disappears with it.

### `Error acquiring the state lock`

A previous run died mid-apply. The error includes a lock ID:

```bash
terragrunt force-unlock <lock-id>
```

On S3 with `use_lockfile`, the lock is an object in the bucket; the error
tells you which one.

### `NoSuchBucket` / `Access Denied` after switching to S3

Either the bucket does not exist (`terragrunt run --all --backend-bootstrap
-- init` creates it) or your credentials cannot reach it
(`aws sts get-caller-identity`).

---

## Dependencies

### `detected no outputs. Either the target module has not been applied yet...`

The classic. The dependency has never been applied, so there are no
outputs to read. Add mocks:

```hcl
dependency "hello" {
  config_path = "../hello"

  mock_outputs = {
    name = "mock-hello"
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan"]
}
```

Then verify with `terragrunt output` **in the dependency's directory**.

### `Unknown variable; There is no variable named "dependency"`

A downstream symptom of the error above: when Terragrunt cannot resolve
outputs, the whole `dependency.<name>` object is unavailable, so the
`inputs` expression fails too. Fix the output resolution, not the
expression.

### `dependency config_path ... does not exist`

`config_path` is relative to the **current unit**, not to `live/`:

```hcl
# from live/dev/app
config_path = "../hello"        # -> live/dev/hello  ✓
config_path = "../../dev/hello" # -> live/dev/hello  ✓ but confusing
```

### Apply used a mock value as if it were real

`apply` was in `mock_outputs_allowed_terraform_commands`. Remove it. Mocks
belong to `validate` and `plan` only.

---

## Orchestration

### `run --all` hangs

Add `--non-interactive`:

```bash
terragrunt run --all --non-interactive -- plan
```

The prompt asks whether to include units *outside* the current directory
that your units depend on.

### `run --all` only sees some units

It discovers from the current directory downward. Run it from `live/`:

```bash
cd live && terragrunt find
```

### Units run in an unexpected order

There is no `dependency` block, or it points at the wrong path. Inspect:

```bash
terragrunt dag graph
```

---

## Everything else

### I broke my `live/` directory

```bash
make solution CH=04
```

This replaces `live/` with the reference state for the end of chapter 4.

### I want to start over completely

```bash
make solution CH=02
make clean
```

### Something is behaving impossibly

Do this, in this order:

```bash
terragrunt render                     # what config did Terragrunt build?
terragrunt find                       # what units does it see?
rm -rf .terragrunt-cache && terragrunt init   # is the cache stale?
TF_LOG=debug terragrunt plan 2>&1 | less       # what is it actually doing?
```
