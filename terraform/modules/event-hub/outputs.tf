output "namespace_name" {
  value = azurerm_eventhub_namespace.this.name
}

output "eventhub_name" {
  value = azurerm_eventhub.this.name
}

output "connection_string" {
  value     = azurerm_eventhub_authorization_rule.send_listen.primary_connection_string
  sensitive = true
}

output "kafka_bootstrap_servers" {
  value = "${azurerm_eventhub_namespace.this.name}.servicebus.windows.net:9093"
}

output "consumer_group_name" {
  value = azurerm_eventhub_consumer_group.this.name
}
