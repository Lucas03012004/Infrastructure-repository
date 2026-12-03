variable "project" {
  description = "Nom court du projet (sans espaces, minuscules)"
  type        = string
}

variable "owner" {
  description = "Nom de l'equipe ou du responsable (tag obligatoire)"
  type        = string
}

variable "environment" {
  description = "Environnement de deploiement (ex: prod)"
  type        = string
  default     = "prod"
}

variable "location" {
  description = "Region Azure autorisee sur l'abonnement Azure for Students"
  type        = string
}

variable "vnet_cidr" {
  description = "Plage CIDR du Virtual Network"
  type        = string
  default     = "10.0.0.0/16"
}

variable "app_subnet_cidr" {
  description = "Plage CIDR du sous-reseau applicatif"
  type        = string
  default     = "10.0.1.0/24"
}

variable "data_subnet_cidr" {
  description = "Plage CIDR du sous-reseau donnees"
  type        = string
  default     = "10.0.2.0/24"
}

variable "alert_email" {
  description = "Adresse email qui recoit les alertes Azure Monitor et Budget"
  type        = string
}

variable "budget_start_date" {
  description = "Date de debut du budget mensuel (1er du mois en cours au format RFC3339)"
  type        = string
  default     = "2026-11-01T00:00:00Z"
}

variable "app_image_tag" {
  description = "Tag de l'image Docker a deployer depuis ACR"
  type        = string
  default     = "1.0.0"
}
