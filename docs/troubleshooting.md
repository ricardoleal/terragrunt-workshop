# Troubleshooting

Workshop steps are in the [Cloud Shell tutorial](../cloudshell-tutorial.md).

## Tools

### `make: command not found`

Install `make`, or run checks directly:

```bash
bash scripts/check.sh
python3 scripts/check-tutorial.py
```

### `terragrunt: command not found` after bootstrap

Add the install directory to this shell or open a new terminal:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

### Wrong Terraform or Terragrunt version

Check active executables and repository pins:

```bash
command -v terraform terragrunt
cat .terraform-version .terragrunt-version
tenv tf detect
tenv tg detect
```

Run `make bootstrap` to install the repository-pinned versions. If another
binary appears earlier on `PATH`, put `~/.local/bin` first.

### Bootstrap or provider download fails

Bootstrap and the first `terraform init` need outbound HTTPS. Check proxy
settings and retry:

```bash
export HTTPS_PROXY=http://proxy.example.com:8080
make bootstrap
```

The provider install may fail separately from bootstrap; retry the Terragrunt
command after network access is restored.

## Floci

`make floci-start` requires a running Docker daemon, the Compose plugin, and
free ports `127.0.0.1:4566` and `127.0.0.1:4500`. If it fails, check:

```bash
docker info
docker compose version
make floci-status
make floci-logs
```

Resolve any port conflict before retrying. Floci uses a persistent directory
under `$HOME`; `make floci-stop` does not delete it. No AWS credentials are
needed for startup. Open the dashboard on port 4500, not `/_floci/ui` on
port 4566: the latter attempts to launch a container through Docker's socket.
The Docker socket is not mounted: Floci services that launch containers,
including Lambda, cannot run their workloads with this setup.

## Disk space

### `no space left on device`

On Google Cloud Shell the home directory and `/var/lib/docker` share one
small persistent disk, so the Floci images and the per-unit
`.terragrunt-cache/` directories compete for the same space. Everything the
workshop can re-create is removable at any time:

```bash
make flush          # remove .terragrunt-cache/ and .terraform/ everywhere
make flush-docker   # also stop Floci and remove its Docker images
```

State files and Floci's data directory under `$HOME` are never touched, so
nothing you applied is lost; the next Terragrunt run or `make floci-start`
rebuilds what was removed.

If space is still short, find what else is using the disk:

```bash
docker system df
du -sh ~/.[!.]* ~/* 2>/dev/null | sort -h | tail
```

`make bootstrap` also sets `TF_PLUGIN_CACHE_DIR` so provider binaries are
stored once and linked into each unit instead of copied, which keeps the
caches small in the first place.

## Terragrunt configuration and dependencies

### `find_in_parent_folders` cannot find a file

Run from the unit directory and check that the requested file exists above
it. `terragrunt render` shows the merged configuration:

```bash
cd dev/hello
terragrunt render
```

### Dependency output is missing during plan

Use the dev stack's `terragrunt run --all ... -- plan` command from stop 10.
The `subnet` dependency allows mock outputs for `plan` and `validate`, so it
can plan before `vpc` has state. Apply the stack with `run --all`; Terragrunt
applies `vpc` first, then passes its real output to `subnet`.

If applying a single dependent unit, apply its dependency first. Mocks are not
configured for apply.

### State appears in an unexpected location

State is local and per unit. The path is derived from
`path_relative_to_include()` in `root.hcl`. From the repository root,
inspect it with:

```bash
find .state -name '*.tfstate' | sort
```

Do not delete `.state` until you no longer need the applied resources/state.

## SOPS + age

### Tour prints the bootstrap fallback instead of sample secrets

From the repository root, bootstrap the local key and encrypted sample, then
export the key path in the same shell used for Terragrunt:

```bash
./scripts/sops-bootstrap.sh
export SOPS_AGE_KEY_FILE="$HOME/.config/sops/age/keys.txt"
```

Re-apply `dev/tour`. The fallback means decryption failed or the encrypted
file is missing; check the key path and rerun bootstrap. The plaintext sample
is ignored by git and should remain local.

## Clean up

The tutorial lists explicit destroy commands for the units used in the
exercise. Keep state files until you no longer need them.
