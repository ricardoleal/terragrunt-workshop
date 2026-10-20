# 1. Setup

**Time:** 5 minutes

## Goal

Confirm your tools work, and understand where everything lives before you
start editing.

## Why it matters

Two people losing ten minutes to a missing binary or a stale Terraform
version is ten minutes the whole room waits for. This chapter is cheap
insurance.

## Do this

### 1. Run the check

From the repository root:

```bash
make check
```

### 2. Install anything that failed

```bash
make bootstrap
export PATH="$HOME/.local/bin:$PATH"
```

That works on macOS, Linux, Cloud Shell and Cloud Workstations. It installs
**tenv** (the version manager) into `~/.local/bin`, adds the `terraform` and
`terragrunt` proxies that read the repository's version files, and seeds the
versions pinned in `mise.toml` into tenv's store — all SHA256-verified. On a
fresh Cloud Shell VM the check above fails because none of the tools are
preinstalled; this is the command that fixes it.

The `export` is only for the terminal that ran the bootstrap. New terminals
read it from your shell rc, and every `make` target adds the directory
itself.

If you would rather install by hand:

```bash
# macOS
brew install tenv

# anywhere else: download the archive for your OS/arch
# https://github.com/tofuutils/tenv/releases
```

Then let tenv install what the version files pin:

```bash
tenv tf detect --install
tenv tg detect --install
```

For the cloud environments, including what survives a reconnect, see
[`platforms.md`](platforms.md).

### 3. tenv runs both binaries (1 minute)

`root.hcl` pins what the *configuration* accepts. It says nothing about which
binary is on your `PATH`:

| Layer            | Pinned in                                   | Enforced by                      |
| ---------------- | ------------------------------------------- | -------------------------------- |
| Terraform core   | `required_version` in `root.hcl`             | `terraform validate`             |
| Providers        | `required_providers` and the lock file       | `terraform init`                 |
| **The binaries** | `.terraform-version`, `.terragrunt-version`  | **tenv, via `~/.local/bin` proxies** |

This repository ships those two files:

```bash
cat .terraform-version .terragrunt-version
```

```
1.16.4
1.1.6
```

`make bootstrap` already installed tenv, so `terraform` and `terragrunt` in
`~/.local/bin` are tenv proxies, not the real binaries. They read the file for
the directory you are in and run that version:

```bash
tenv tf detect      # Terraform 1.16.4 will be run from this directory.
tenv tg detect      # Terragrunt 1.1.6 will be run from this directory.
```

From now on, everything — `terraform init`, `terragrunt plan`, `make validate` —
goes through tenv. Change `.terraform-version`, and the next command runs the
new version. If tenv does not have it yet, `detect` still says `will be run`,
and the call then fails with `no compatible version found locally`; install it
with `--install`, or set auto-install once in your shell rc:

```bash
export TENV_AUTO_INSTALL=true      # detect/use download a missing pinned version
export TOFUENV_AUTO_INSTALL=false  # optional: we run Terraform, not OpenTofu
```

`make bootstrap` seeds the pinned pair straight from the vendors' download
URLs, so the workshop never touches the GitHub API. tenv's own installer does
(for Terragrunt, not Terraform), so a new version in a classroom can be
rate-limited — `TENV_GITHUB_TOKEN` raises the limit (see troubleshooting).

Without a version file, tenv has nothing to go on: it uses its global default
or asks GitHub for the **latest** release. That is how two engineers end up on
different Terragrunt versions while sharing one `root.hcl`.

`mise.toml` carries the same two numbers for people who use mise elsewhere;
here, tenv is what runs.

### 4. (Optional) Start the local AWS emulator

Chapter 6 runs the same S3 backend you would use in production, against a
local emulator, so you can see remote state without an AWS account:

```bash
make emulator
```

It downloads two binaries on first use (`fakecloud` and `s5cmd`, about 80 MB)
and takes under a minute. Nothing else in the workshop needs it, so you can
also run it later, right before chapter 6. `make emulator-down` stops it.

### 5. Tour the repository

```bash
tree -L 2 -a -I '.git|.terragrunt-cache'
```

```
.
├── .terraform-version   # the terraform binary this repo expects (tenv/tfenv)
├── .terragrunt-version  # the terragrunt binary this repo expects
├── baseline/            # plain Terraform: the "before"
│   ├── dev/main.tf
│   └── prod/main.tf
├── docs/                # this workshop
├── live/                # YOUR workspace — you build here
│   └── README.md
├── modules/             # the Terraform code, shared by every unit
│   ├── app/main.tf
│   └── hello/main.tf
├── scripts/             # check.sh, bootstrap.sh, emulator.sh and helpers
├── solutions/           # answer key, one snapshot per chapter
├── Makefile
└── mise.toml
```

Three rules for the rest of the workshop:

1. **Terraform code goes in `modules/`.** You will not edit it today.
2. **Terragrunt configuration goes in `live/`.** That is your work.
3. **`solutions/` is the answer key.** Read it if you are stuck; do not
   edit it.

### 6. Learn the reset button now, before you need it

```bash
make solution CH=02     # end of chapter 2
make solution CH=03     # end of chapter 3
make solution CH=04     # end of chapter 4
make solution CH=05     # the finished repository
make solution CH=06     # chapter 6: the S3 backend
```

This replaces the contents of `live/` with that chapter's reference
state. It deletes your uncommitted changes in `live/`. That is the point.

### 7. Know where the answers are in the command line

```bash
make help
```

## You should see

```bash
$ make check
Checking your workshop prerequisites...

  ok   tenv 4.15.1 (runs terraform and terragrunt)
  ok   terraform 1.16.4 (need >= 1.6.0)
  ok   terragrunt 1.1.6 (need >= 1.0.0)

You are ready. Open docs/00-the-problem.md.
```

If you also have OpenTofu installed, an extra line tells you so. It is
informational; the labs use `terraform`.

And if you ran the optional emulator step:

```bash
$ make emulator
  ok   fakecloud v0.51.0 listening on http://127.0.0.1:4566
  ok   bucket s3://tg-state ready
```

`make emulator` is safe to re-run: it skips anything already installed and
already running, and it keeps the bucket between runs.

## One thing to know before chapter 2

Terragrunt never runs Terraform inside your unit directory. It copies the
module into a hidden cache directory and runs Terraform there:

```
live/dev/hello/
├── terragrunt.hcl
└── .terragrunt-cache/     # a copy of modules/hello, plus state, plus generated files
```

You will inspect that directory in the next chapter. It explains almost
every surprising behaviour in this workshop, including where state goes
and why editing a generated file does nothing.

## If it breaks

| Symptom                                          | Fix                                                                                                                                                   |
| ------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| `make: command not found`                        | No `make`. Run `bash scripts/check.sh` instead; the rest of the workshop still works.                                                                 |
| `terragrunt: command not found` after installing | Your `PATH` does not include the install directory. `echo $PATH`, then run `export PATH="$HOME/.local/bin:$PATH"` or reinstall to `/usr/local/bin`.   |
| `make check` says terraform is too old           | You have another Terraform earlier in `PATH`. `which -a terraform` will show it.                                                                      |
| Clipboard paste does nothing in the browser      | Use `Ctrl+Shift+V` on Linux/Windows or `Cmd+V` on macOS.                                                                                              |
| `solutions/` is missing                          | You downloaded a ZIP of a single branch instead of cloning. Clone the repository properly — Terragrunt's `get_repo_root()` needs a real git checkout. |

Next: [Your first unit](02-first-unit.md).
