# Terragrunt Workshop

A two-hour, hands-on introduction to [Terragrunt](https://terragrunt.com).

You will start with duplicated Terraform and end with a small, realistic
multi-environment repository where the backend, provider versions, and
shared inputs are defined exactly once.

**No cloud account required.** Every lab uses the tiny `hashicorp/random`
provider, and the S3 backend chapter runs against a local emulator
(`make emulator`) instead of AWS. That emulator is one static binary — no
Docker, no credentials, no signup — so you can complete the whole workshop
offline after the first `terraform init`. Nothing is created outside your
laptop.

> This workshop targets **Terragrunt v1** and **Terraform >= 1.6**. The
> commands used here (`terragrunt run --all`, `terragrunt find`,
> `terragrunt dag`) do not exist in v0.x, where you would find `run-all`
> and no discovery commands.

---

## Run it in a browser

[![Open in Cloud Shell](https://gstatic.com/cloudssh/images/open-btn.svg)](https://ssh.cloud.google.com/cloudshell/open?cloudshell_git_repo=https://github.com/ricardoleal/terragrunt-workshop&cloudshell_git_branch=main&cloudshell_workspace=.&cloudshell_tutorial=docs/cloudshell-tutorial.md&cloudshell_open_in_editor=docs/01-setup.md&show=ide%2Cterminal)

The button above gives you a free Google Cloud Shell VM with the repository
already cloned, the editor open on the repo, and a step-by-step panel on the
right that follows the chapters. It needs no cloud project and no billing.

The badge clones into `~/cloudshell_open/terragrunt-workshop` and opens the
terminal there. Then:

```bash
make bootstrap
export PATH="$HOME/.local/bin:$PATH"   # or open a new terminal
make check
```

(If you cloned by hand instead, `cd ~/terragrunt-workshop` first.)

Work through the panel on the right: each step copies its commands straight
into the terminal and opens the matching chapter in the editor. If you close
it, run `cloudshell launch-tutorial docs/cloudshell-tutorial.md`. You can
still press `Ctrl+Shift+V` on any chapter for a side-by-side preview.

Cloud Shell keeps your `$HOME` (5 GB) between sessions, so you can stop and
resume. Full details, including Google Cloud Workstations for company
onboarding: [`docs/platforms.md`](docs/platforms.md).

---

## What you will build

```
live/
├── root.hcl                  # backend, provider, versions, shared inputs
├── dev/
│   ├── hello/terragrunt.hcl
│   └── app/terragrunt.hcl    # consumes hello's output
└── prod/
    ├── hello/terragrunt.hcl  # byte-for-byte identical to dev
    └── app/terragrunt.hcl
```

Four units, two environments, one shared configuration file, and four
independent state files.

---

## Before you start

You need:

| Tool | Version | Check |
|---|---|---|
| tenv | installed by `make bootstrap` | `tenv version` |
| Terraform | 1.16.4, run through tenv | `terraform version` |
| Terragrunt | 1.1.6, run through tenv | `terragrunt --version` |
| Git | any | `git --version` |

Two files at the repository root — `.terraform-version` and
`.terragrunt-version` — decide which binaries run. `make bootstrap` installs
**tenv** (the version manager), the `terraform`/`terragrunt` proxies that read
those files, and the pinned releases themselves, so every checkout and every
machine runs the same pair.

Clone, then let the repository install them:

```bash
git clone git@github.com:ricardoleal/terragrunt-workshop.git
cd terragrunt-workshop
make bootstrap     # installs tenv + terraform 1.16.4 + terragrunt 1.1.6
export PATH="$HOME/.local/bin:$PATH"   # or open a new terminal
make check
```

Chapter 6 also uses the local S3 emulator. `make emulator` installs it
(fakecloud + s5cmd, ~80 MB) and starts it; run it now or when you reach the
chapter. It needs no AWS account and no Docker.

`make bootstrap` is safe to re-run: it verifies SHA256 checksums, skips
anything already installed, and only touches your shell rc when it actually
installs something. Prefer to manage tenv yourself?

```bash
brew install tenv                    # macOS; other platforms: tenv releases page
tenv tf detect --install
tenv tg detect --install
```

If anything looks off, [`docs/platforms.md`](docs/platforms.md) covers local,
Cloud Shell and Cloud Workstations setups, plus the install failures you are
most likely to hit.

`make check` should print something like:

```
Checking your workshop prerequisites...

  ok   tenv 4.15.1 (runs terraform and terragrunt)
  ok   terraform 1.16.4 (need >= 1.6.0)
  ok   terragrunt 1.1.6 (need >= 1.0.0)

You are ready. Open docs/00-the-problem.md.
```

If it prints `FAIL`, fix that before continuing. Chapter 1 has the details.

---

## Agenda

| Time | Chapter | What happens |
|---|---|---|
| 0:00 | [The problem](docs/00-the-problem.md) | Welcome, `make check`, deploy duplicated Terraform. |
| 0:15 | [Setup](docs/01-setup.md) | Verify tools, tour the repo. |
| 0:18 | [Your first unit](docs/02-first-unit.md) | One module, one `terragrunt.hcl`. |
| 0:35 | [DRY with includes](docs/03-dry-with-includes.md) | `root.hcl` owns backend, providers, inputs. |
| 0:55 | [Dependencies](docs/04-dependencies.md) | `app` reads `hello`'s output, with mocks. |
| 1:15 | [Orchestration](docs/05-orchestration.md) | `run --all`, DAG order, filtering. |
| 1:35 | [Backends](docs/06-backends.md) | Swap local state for a real S3 bucket (local emulator), then tear down. |
| 1:50 | Wrap-up | Cheat sheet, next steps, questions. |

Chapters 5 and 6 are marked **optional** in the docs. If the room is behind,
stop after chapter 4 and walk through the rest as a demo. Chapter 6 needs
`make emulator`; run it during setup so the ~75 MB download is not part of
the chapter.

Reference material you will keep coming back to:

- [`docs/cheat-sheet.md`](docs/cheat-sheet.md) — commands and HCL blocks on one page
- [`docs/troubleshooting.md`](docs/troubleshooting.md) — every error the labs can produce
- [`docs/platforms.md`](docs/platforms.md) — local, Cloud Shell and Workstations setup
- [`docs/cloudshell-tutorial.md`](docs/cloudshell-tutorial.md) — the step-by-step Cloud Shell sidebar
- [`docs/instructor-guide.md`](docs/instructor-guide.md) — for whoever is running the session

---

## How to follow along

1. Work in `live/`. It starts almost empty; you fill it in chapter by chapter.
2. Type the files yourself rather than copy-pasting. It is a two-hour
   workshop and the muscle memory is the point. If you get stuck in Cloud
   Shell, the sidebar shows the same files step by step.
3. Commit after each chapter if you like. Your git history becomes your
   own record of the workshop.
4. If you fall behind, catch up in one command:

   ```bash
   make solution CH=03     # 02, 03, 04, 05 or 06
   ```

   This **overwrites everything in `live/`** with the reference state for
   the end of that chapter. Your own uncommitted work there is lost.

`baseline/`, `modules/`, and `solutions/` are read-only for you:
`baseline/` is the "before" example, `modules/` holds the Terraform code,
and `solutions/` is the answer key.

---

## Using OpenTofu instead

Terragrunt works with both. This workshop uses `terraform` because that is
what most attendees already have, but every command works with OpenTofu:

```bash
export TG_TF_PATH=tofu        # or pass --tf-path tofu
```

The HCL is identical. Nothing in the labs depends on Terraform-only
features.

---

## Cleaning up

The labs create only local state files, a cache directory, and — if you did
chapter 6 — the emulator's bucket. To remove the local files:

```bash
make clean
```

The emulator keeps its bucket outside the repository, so `make clean` cannot
touch it. Stop the server, and delete the bucket if you want:

```bash
make emulator-down
rm -rf ~/.local/share/terragrunt-workshop
```

Nothing was ever created in a cloud account.

---

## License

MIT. See [LICENSE](LICENSE).
