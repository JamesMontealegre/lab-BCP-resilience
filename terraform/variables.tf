variable "location" {
  description = "Azure region for all resources"
  type        = string
  default     = "eastus2"
}

variable "resource_group_name" {
  description = "Name of the resource group"
  type        = string
  default     = "rg-ntlc-resilience-lab"
}

variable "environment" {
  description = "Environment tag"
  type        = string
  default     = "lab"
}

# AKS
variable "aks_kubernetes_version" {
  description = "Kubernetes version for AKS cluster"
  type        = string
  default     = "1.29"
}

variable "aks_node_count" {
  description = "Number of nodes in the default pool"
  type        = number
  default     = 2
}

variable "aks_vm_size" {
  description = "VM size for AKS nodes"
  type        = string
  default     = "Standard_B2s"
}

# SQL Server
variable "sql_admin_user" {
  description = "SQL Server administrator login"
  type        = string
  sensitive   = true
}

variable "sql_admin_password" {
  description = "SQL Server administrator password"
  type        = string
  sensitive   = true
}

# Tags
variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default = {
    project     = "ntlc-resilience-lab"
    team        = "squad-plataforma-ob-web"
    managed-by  = "terraform"
    auto-shutdown = "true"
  }
}
