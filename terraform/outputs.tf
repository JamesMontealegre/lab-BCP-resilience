# AKS
output "aks_cluster_name" {
  value = module.aks.cluster_name
}

output "aks_kube_config" {
  value     = module.aks.kube_config_raw
  sensitive = true
}

# ACR
output "acr_login_server" {
  value = module.acr.login_server
}

output "acr_name" {
  value = module.acr.name
}

# Redis
output "redis_hostname" {
  value = module.redis.hostname
}

output "redis_ssl_port" {
  value = module.redis.ssl_port
}

output "redis_primary_key" {
  value     = module.redis.primary_access_key
  sensitive = true
}

# SQL Server
output "sql_server_fqdn" {
  value = module.sql_server.server_fqdn
}

output "sql_database_name" {
  value = module.sql_server.database_name
}

# Event Hub
output "eventhub_connection_string" {
  value     = module.event_hub.connection_string
  sensitive = true
}

output "kafka_bootstrap_servers" {
  value = module.event_hub.kafka_bootstrap_servers
}

# Resource Group
output "resource_group_name" {
  value = var.resource_group_name
}
