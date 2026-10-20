# Running this workshop in the cloud

The workshop runs unchanged in three environments. All of them use the same
repository, the same six chapters, and the same `make` commands.

|             | Local            | Google Cloud Shell                | Cloud Workstations               |
| ----------- | ---------------- | --------------------------------- | -------------------------------- |
| Setup       | `make bootstrap` | `make bootstrap`                  | GCP project + workstation config |
| Cost        | Free             | Free (quotas apply)               | Paid, per running hour           |
| Editor      | Your own         | Browser (Code OSS)                | Browser (Code OSS) or JetBrains  |
| Persistence | Your disk        | 5 GB `$HOME`, survives VM discard | Persistent home disk             |
| Best for    | Everyday work    | Public workshops                  | Company onboarding               |

Nothing in the labs needs a cloud account: the modules only use the
`hashicorp/random` provider, and chapter 6 runs its S3 backend against a
local emulator started by `make emulator`. That emulator is a single binary —
no Docker, no account, no credentials.

---

## Google Cloud Shell (recommended for a public workshop)

Cloud Shell gives each attendee a free Debian VM with a browser editor. It is
the lowest-friction option: no cloud project, no billing, no local install.

### Start

1. Open <https://shell.cloud.google.com> (or use the **Open in Cloud Shell**
   button in the README, which clones the repository, opens the editor and
   launches the sidebar tutorial for you).
2. If you did not use the button:

   ```bash
   git clone https://github.com/ricardoleal/terragrunt-workshop.git
   cd terragrunt-workshop
   cloudshell launch-tutorial docs/cloudshell-tutorial.md
   ```

3. Install the tools:

   ```bash
   make bootstrap
   export PATH="$HOME/.local/bin:$PATH"
   make check
   ```

   Terraform is **not** preinstalled in Cloud Shell, so the bootstrap installs
   tenv and its `terraform`/`terragrunt` proxies into `$HOME/.local/bin`, then
   seeds the pinned releases into `$HOME/.tenv` (SHA256-verified, and skipped
   when already present). The `export` is only needed in the terminal that ran
   the bootstrap: new terminals read your shell rc, and `make` targets add the
   directory themselves. The version files are what the proxies read, so
   `tenv tf detect` shows the pair Cloud Shell will run.

4. Open the editor with `cloudshell edit .`, or click **Open Editor**.

The badge uses these [Open in Cloud Shell](https://cloud.google.com/shell/docs/open-in-cloud-shell)
parameters: the repo, branch `main`, workspace `.`, the tutorial file, the
first chapter to open, and `show=ide,terminal`. Because this repository is not
owned by Google, the session does not get your `gcloud` credentials. That is
fine: the workshop never calls Google APIs.

### What survives

- `$HOME` is a 5 GB persistent disk. Your clone, the installed binaries,
  tenv's version store (`~/.tenv`) and your Terraform state all live there and
  survive for the next session.
- The chapter 6 emulator (`fakecloud`, ~200 MB once extracted, plus `s5cmd`)
  installs into `$HOME/.local/bin`, and its bucket lives in
  `$HOME/.local/share/terragrunt-workshop`. Both survive a VM restart; only
  the running process does not, so run `make emulator` again next session and
  the state is right where you left it. If disk is tight, skip the emulator:
  it is only needed for chapter 6.
- The badge clones into `~/cloudshell_open/terragrunt-workshop`. A manual
  `git clone` puts it wherever you run it.
- The **VM** is discarded after about an hour of inactivity. Anything outside
  `$HOME` (including `apt` packages) is gone.
- **Do not use ephemeral mode.** It skips the persistent disk, so the repo and
  your work vanish when the session ends.

Google documents that repositories it does not own may open in a restricted,
temporary environment. If your files are gone the next day, launch
<https://shell.cloud.google.com> normally and clone by hand; that path always
uses the persistent disk.

If you come back the next day:

```bash
cd ~/cloudshell_open/terragrunt-workshop   # or wherever you cloned it
make check
```

Your Terraform state is in `$HOME`, so it survives too: `terragrunt plan`
should report no changes for anything you already applied. If `$HOME` really
was reset (for example you used ephemeral mode), there is nothing to recover.
Re-clone, run `make bootstrap`, and `terragrunt run --all -- apply` will
simply create the resources again; they are disposable.

### Install the tools on every session start (optional)

Cloud Shell runs `~/.customize_environment` when the VM boots. It only takes
effect on the **next** session, which surprises people, so treat it as a
convenience rather than the primary path:

```bash
cat > ~/.customize_environment <<'EOF'
#!/bin/bash
[ -d "$HOME/cloudshell_open/terragrunt-workshop" ] && \
  cd "$HOME/cloudshell_open/terragrunt-workshop" && \
  bash scripts/bootstrap.sh >> "$HOME/bootstrap.log" 2>&1
EOF
chmod +x ~/.customize_environment
```

Logs land in `~/bootstrap.log` if something goes wrong. This hook installs
tenv and the pinned pair only; run `make emulator` when you reach chapter 6.
The emulator's data persists in `$HOME` either way.

### The tutorial panel and the editor

The badge opens three things at once: the file tree, a tutorial panel on the
right, and the terminal at the bottom.

```text
+---------------------------+------------------+
| docs/02-first-unit.md     | tutorial panel   |
| (the chapter, editable)   | (step by step)   |
+---------------------------+------------------+
| terminal (Ctrl+`)                            |
+----------------------------------------------+
```

- The panel is the full walkthrough in
  [`cloudshell-tutorial.md`](cloudshell-tutorial.md): each step shows the
  file to create, the commands to run, and a link to the chapter for the long
  explanation. The chapters remain the reference; the panel is the guided
  path. `make tutorial-check` keeps its HCL snippets valid and formatted.
- Terminal blocks in the panel are marked `sh`, so they render with a button
  that copies the command into Cloud Shell. You still press Enter.
- If you close the panel, reopen it with:

  ```bash
  cloudshell launch-tutorial docs/cloudshell-tutorial.md
  ```

- Prefer a plain Markdown preview instead? Open any chapter and press
  `Ctrl+Shift+V`, then drag the preview tab to the right.

`make solution CH=03` restores `live/` if you fall behind.

---

## Google Cloud Workstations

Cloud Workstations is the managed, persistent option: a per-user container
running Code OSS or a JetBrains IDE, backed by a persistent home disk. It
requires a Google Cloud project, the Workstations API, and billing, so it is
the right choice for company onboarding rather than a public meetup.

### One-time setup (workshop owner)

1. Create a workstation cluster and a workstation configuration in the region
   closest to your attendees.
2. Use one of the preconfigured base images, for example:

   ```text
   us-central1-docker.pkg.dev/cloud-workstations-images/predefined/code-oss:latest
   ```

3. Keep the default **persistent home directory**. The repository, the
   installed binaries and Terraform state all live in `$HOME`.

You do not need a custom container image. The bootstrap script installs the
tools at runtime, and it never requires `sudo`, so it works even when
`CLOUD_WORKSTATIONS_CONFIG_DISABLE_SUDO` is set.

### Per attendee

```bash
git clone https://github.com/ricardoleal/terragrunt-workshop.git
cd terragrunt-workshop
make bootstrap
make check
```

To make it automatic on every workstation start, use the per-user hook. It
runs as `user`, once per start, before the IDE is fully up:

```bash
mkdir -p ~/.workstation
cat > ~/.workstation/customize_environment <<'EOF'
#!/bin/bash
[ -d "$HOME/cloudshell_open/terragrunt-workshop" ] && \
  cd "$HOME/cloudshell_open/terragrunt-workshop" && \
  bash scripts/bootstrap.sh >> "$HOME/bootstrap.log" 2>&1
EOF
chmod +x ~/.workstation/customize_environment
```

Logs: `~/bootstrap.log`, `/var/log/customize_environment`, and the
workstation's container output logs.

### Two things to know

- **Do not bake the repository into a custom image.** `/home` is mounted at
  container start and overwrites anything placed there at build time. Use the
  startup hook instead.
- **Stop workstations after the session.** You are billed while they run.
  Configure an idle timeout on the workstation configuration.

---

## Local machine

```bash
make bootstrap      # installs tenv + the pinned pair; safe to re-run
export PATH="$HOME/.local/bin:$PATH"   # or open a new terminal
make check
```

`terraform` and `terragrunt` are tenv proxies here. If you use another version
manager on the side, keep `~/.local/bin` first so the proxies are what runs.

---

## Troubleshooting

| Symptom                                                   | Fix                                                                                                                                                                     |
| --------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `make: command not found`                                 | Cloud images have `make`. Locally, run `bash scripts/bootstrap.sh` and `bash scripts/check.sh` directly.                                                                |
| `curl: (56)` / timeout during bootstrap                   | Outbound HTTPS to `releases.hashicorp.com` and `github.com` is blocked. Use a proxy, or run the bootstrap on another machine and copy `~/.local/bin` and `~/.tenv` across. |
| `terragrunt: command not found` in a new terminal         | The bootstrap added `~/.local/bin` to your shell rc. Open a new terminal, or run `export PATH="$HOME/.local/bin:$PATH"`.                                                |
| Bootstrap says "already installed" but `make check` fails | Another binary earlier in `PATH`. Run `which -a terraform terragrunt`.                                                                                                  |
| Cloud Shell disconnected mid-chapter | Reconnect: `cd ~/cloudshell_open/terragrunt-workshop && make check`. State is in `$HOME` and survives. |
| `terragrunt: command not found` right after `make bootstrap` | That shell still has the old `PATH`. Run `export PATH="$HOME/.local/bin:$PATH"`, or open a new terminal. `make` targets work without it. |
| `make check` says terraform is too old, but bootstrap just installed it | `~/.local/bin` is not first in `PATH`, so a system binary shadows the tenv proxy. `which -a terraform`; prepend the directory.                                              |
| Files disappeared after the session                       | You were in ephemeral mode, or `$HOME` was reset. Re-clone and run `make bootstrap`.                                                                                    |
| Paste does not work in the browser terminal               | `Ctrl+Shift+V` (Linux/Windows) or `Cmd+V` (macOS).                                                                                                                      |
| First `terragrunt init` is slow                           | It downloads the `random` provider (~5 MB) once per unit cache. Later runs are fast.                                                                                    |
| `~/.local/bin` fills up                                   | It holds tenv and its proxies (~20 MB); the releases live in `~/.tenv` (~200 MB), plus, after chapter 6, `fakecloud` (~200 MB) and `s5cmd` (~15 MB). `make clean` removes caches, not the tools. |
| `make emulator` cannot reach github.com                   | Proxy or locked-down network. Export `HTTPS_PROXY`, or copy the `fakecloud` and `s5cmd` binaries from another machine into `~/.local/bin`.                             |
| `make emulator` says the port is in use                   | Another emulator is running. `make emulator-down`, or check `curl 127.0.0.1:4566/_fakecloud/health`.                                                                   |
