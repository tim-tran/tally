variable "ssh_public_key" {
  description = "The maintainer's public SSH key."
  type        = string
}

variable "deploy_public_key" {
  description = "The public half of the SSH key that GitHub Actions deploys with."
  type        = string
}

# No default, so that nobody moves the live address by forgetting this setting.
variable "attach_fixed_address" {
  description = "Whether the fixed address points to this server. Use false while testing a new one."
  type        = bool
}
