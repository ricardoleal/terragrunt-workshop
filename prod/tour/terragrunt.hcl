# The functions lab for prod. The lab is written once, in
# tour.hcl, and found by walking up the folders:
# this unit only picks which root and which lab to include.
include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "tour" {
  path = find_in_parent_folders("tour.hcl")
}
