# =============================================================
# The functions lab: one value per function from the guide.
# Apply dev/tour or prod/tour, then run `terragrunt output values`
# and see every function result at once.
#
# Both environments include this file, so the lab is written once.
# Everything that differs between them comes from the env.hcl the
# unit finds one folder up, and from the unit's own folder path.
# =============================================================

# The mirror module: no resources, it only echoes the computed
# `values` map back as outputs.
# https://docs.terragrunt.com/reference/hcl/functions/get_repo_root/
terraform {
  source = "${get_repo_root()}/modules/tour"
}

locals {
  # ---- Section 1: finding and reading config --------------------

  # read_terragrunt_config opens env.hcl; find_in_parent_folders
  # walks up until it finds it. Same two lines work from any depth.
  # https://docs.terragrunt.com/reference/hcl/functions/read_terragrunt_config/
  # https://docs.terragrunt.com/reference/hcl/functions/find_in_parent_folders/
  env_cfg = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals

  # get_env reads your shell; second value is the fallback.
  # https://docs.terragrunt.com/reference/hcl/functions/get_env/
  tour_mode = get_env("TOUR_MODE", "demo")

  # ---- Section 2: paths -----------------------------------------

  # Folder of the unit's terragrunt.hcl (absolute) — also when the
  # locals live in this included file.
  # https://docs.terragrunt.com/reference/hcl/functions/get_terragrunt_dir/
  here = get_terragrunt_dir()

  # Folder of root.hcl — handy for files shared by all units
  # (here: the sample data used in the next section).
  # https://docs.terragrunt.com/reference/hcl/functions/get_parent_terragrunt_dir/
  parent = get_parent_terragrunt_dir()

  # From the root folder DOWN to here:  dev/tour / prod/tour
  # https://docs.terragrunt.com/reference/hcl/functions/path_relative_to_include/
  from_root = path_relative_to_include()

  # From here back UP to the root folder:  ../..
  # https://docs.terragrunt.com/reference/hcl/functions/path_relative_from_include/
  to_root = path_relative_from_include()

  # Git repository root, and where this unit sits in it.
  # https://docs.terragrunt.com/reference/hcl/functions/get_path_from_repo_root/
  # https://docs.terragrunt.com/reference/hcl/functions/get_path_to_repo_root/
  repo_root = get_repo_root()
  from_repo = get_path_from_repo_root() # <env>/tour
  to_repo   = get_path_to_repo_root()   # ../..

  # Names you can derive from paths.
  # https://developer.hashicorp.com/terraform/language/functions/basename
  # https://developer.hashicorp.com/terraform/language/functions/dirname
  stack    = basename(get_terragrunt_dir())          # tour
  unit_env = basename(dirname(get_terragrunt_dir())) # dev or prod

  # ---- Section 4: running things --------------------------------

  # Runs a shell command and returns its output. --terragrunt-quiet keeps the
  # command's own output off stdout; without it every read of this file would
  # print the short SHA, and stop 3 saves that output to a file.
  # Runs every time the file is read: keep it fast, never print secrets.
  # https://docs.terragrunt.com/reference/hcl/functions/run_cmd/
  git_sha = run_cmd("--terragrunt-quiet", "git", "rev-parse", "--short", "HEAD")

  # Which operating system terragrunt is running on.
  # https://docs.terragrunt.com/reference/hcl/functions/get_platform/
  os = get_platform()

  # ---- Section 6: normal Terraform functions --------------------
  # Terragrunt supports Terraform-compatible built-in functions:
  # https://docs.terragrunt.com/reference/hcl/functions/#opentofuterraform-built-in-functions

  # merge: shared defaults + overrides, last one wins.
  # https://developer.hashicorp.com/terraform/language/functions/merge
  common = { team = "platform", managed_by = "terragrunt" }
  merged = merge(local.common, { name = "orders-${local.env_cfg.env}", retention = 3600 })

  # try: fall back instead of crashing. env.hcl has no
  # instance_size, so the fallback wins here.
  # https://developer.hashicorp.com/terraform/language/functions/try
  fallback_size = try(local.env_cfg.instance_size, "small")

  # lookup: read a map key with a default.
  # https://developer.hashicorp.com/terraform/language/functions/lookup
  sizes = { dev = "small", prod = "large" }
  size  = lookup(local.sizes, local.env_cfg.env, "small")

  # format: build text with placeholders.
  # https://developer.hashicorp.com/terraform/language/functions/format
  queue_name = format("%s-%s-queue", local.env_cfg.env, "orders")

  # split + join: cut a path into pieces, glue them back differently.
  # https://developer.hashicorp.com/terraform/language/functions/split
  # https://developer.hashicorp.com/terraform/language/functions/join
  parts = split("/", path_relative_to_include()) # ["<env>", "tour"]
  slug  = join("-", local.parts)                 # <env>-tour

  # regex: pull part of a text out.
  # https://developer.hashicorp.com/terraform/language/functions/regex
  version = regex("v([0-9]+\\.[0-9]+\\.[0-9]+)", "release-v1.2.3")[0] # 1.2.3

  # file + jsondecode / yamldecode: read data files.
  # https://developer.hashicorp.com/terraform/language/functions/file
  # https://developer.hashicorp.com/terraform/language/functions/jsondecode
  # https://developer.hashicorp.com/terraform/language/functions/yamldecode
  config = jsondecode(file("${local.parent}/data/config.json"))
  tags   = yamldecode(file("${local.parent}/data/tags.yaml"))

  # templatefile: read a file and fill in placeholders.
  # https://developer.hashicorp.com/terraform/language/functions/templatefile
  user_data = templatefile("${local.parent}/data/init.sh.tpl", { env = local.env_cfg.env })

  # ---- Section 5: secrets via sops ------------------------------
  # scripts/sops-bootstrap.sh encrypts data/secrets.yaml with a
  # local age key. If the encrypted file is missing, or was
  # encrypted for another key, try() falls back instead of
  # crashing — the same try() pattern as above. Terragrunt needs
  # SOPS_AGE_KEY_FILE in its environment to decrypt.
  # https://docs.terragrunt.com/reference/hcl/functions/sops_decrypt_file/
  secrets = try(
    yamldecode(sops_decrypt_file("${local.parent}/data/secrets.enc.yaml")),
    { db_password = "bootstrap first: $(git rev-parse --show-toplevel)/scripts/sops-bootstrap.sh", api_token = "" },
  )

  # Collect one value per function group and hand them to the module.
  # The module has no resources, so apply is instant and output
  # prints everything back.
  values = {
    # section 1
    env_cfg   = local.env_cfg
    tour_mode = local.tour_mode
    # section 2
    here      = local.here
    parent    = local.parent
    from_root = local.from_root
    to_root   = local.to_root
    repo_root = local.repo_root
    from_repo = local.from_repo
    to_repo   = local.to_repo
    stack     = local.stack
    unit_env  = local.unit_env
    # section 4
    git_sha = local.git_sha
    os      = local.os
    # section 6
    merged        = local.merged
    fallback_size = local.fallback_size
    size          = local.size
    queue_name    = local.queue_name
    slug          = local.slug
    version       = local.version
    config        = local.config
    tags          = local.tags
    user_data     = local.user_data
    # section 5
    db_password = local.secrets.db_password
    api_token   = local.secrets.api_token
  }
}

inputs = {
  values = local.values
}

# ---- Section 3: dependencies --------------------------------
# Dependencies are covered separately in stop 10:
# dev/subnet reads the output from dev/vpc.

# ---- Section 5: sops ------------------------------------------
# Already live in the locals above, via try(): it decrypts the
# file that scripts/sops-bootstrap.sh encrypted with your local
# age key. Without the bootstrap (or with the key not exported),
# the fallback values win.
