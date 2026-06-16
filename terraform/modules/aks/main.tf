resource "azurerm_kubernetes_cluster" "this" {
  name                = var.name
  location            = var.location
  resource_group_name = var.resource_group_name
  dns_prefix          = replace(var.name, "-", "")
  kubernetes_version  = var.kubernetes_version
  tags                = var.tags

  default_node_pool {
    name                        = "default"
    node_count                  = var.node_count
    vm_size                     = var.vm_size
    os_disk_size_gb             = 30
    temporary_name_for_rotation = "tmppool"
  }

  identity {
    type = "SystemAssigned"
  }

  oms_agent {
    log_analytics_workspace_id = var.log_analytics_workspace_id
  }

  network_profile {
    network_plugin = "azure"
    network_policy = "calico"
  }
}
