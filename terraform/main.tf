resource "azurerm_resource_group" "lab" {
  name     = var.resource_group_name
  location = var.location
  tags     = var.tags
}

# --- Monitoring (must be created first, AKS depends on it) ---

module "monitoring" {
  source = "./modules/monitoring"

  name                = "log-ntlc-resilience-lab"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags
}

# --- AKS ---

module "aks" {
  source = "./modules/aks"

  name                       = "aks-ntlc-resilience-lab"
  location                   = azurerm_resource_group.lab.location
  resource_group_name        = azurerm_resource_group.lab.name
  kubernetes_version         = var.aks_kubernetes_version
  node_count                 = var.aks_node_count
  vm_size                    = var.aks_vm_size
  log_analytics_workspace_id = module.monitoring.workspace_id
  tags                       = var.tags
}

# --- ACR (depends on AKS for role assignment) ---

module "acr" {
  source = "./modules/acr"

  name                               = "acrntlcresiliencelab"
  location                           = azurerm_resource_group.lab.location
  resource_group_name                = azurerm_resource_group.lab.name
  aks_kubelet_identity_object_id     = module.aks.kubelet_identity_object_id
  tags                               = var.tags
}

# --- Redis ---

module "redis" {
  source = "./modules/redis"

  name                = "redis-ntlc-resilience-lab"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags
}

# --- SQL Server ---

module "sql_server" {
  source = "./modules/sql-server"

  server_name         = "sql-ntlc-resilience-lab"
  database_name       = "ntlc-resilience-lab-db"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  admin_login         = var.sql_admin_user
  admin_password      = var.sql_admin_password
  tags                = var.tags
}

# --- Event Hub (Kafka) ---

module "event_hub" {
  source = "./modules/event-hub"

  namespace_name      = "ehub-ntlc-resilience-lab"
  eventhub_name       = "lab-account-order-approval"
  consumer_group_name = "lab-account-order-group"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags
}
