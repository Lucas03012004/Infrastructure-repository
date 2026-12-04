variable "name_prefix" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "resource_group_id" {
  type = string
}

variable "lb_id" {
  type = string
}

variable "alert_email" {
  type = string
}

variable "budget_start_date" {
  type = string
}

variable "tags" {
  type = map(string)
}
