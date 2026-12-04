variable "name_prefix" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "app_subnet_id" {
  type = string
}

variable "lb_backend_pool_id" {
  type = string
}

variable "managed_identity_id" {
  type = string
}

variable "managed_identity_principal_id" {
  type = string
}

variable "managed_identity_client_id" {
  type = string
}

variable "key_vault_uri" {
  type = string
}

variable "storage_account_name" {
  type = string
}

variable "app_insights_connection_string" {
  type      = string
  sensitive = true
}

variable "action_group_id" {
  type = string
}

variable "app_image_tag" {
  type = string
}

variable "tags" {
  type = map(string)
}

variable "worker_location" {
  description = "Region du conteneur worker (null = meme region que le reste)"
  type        = string
  default     = null
}
