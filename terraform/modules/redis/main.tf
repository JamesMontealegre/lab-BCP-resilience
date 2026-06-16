resource "azurerm_redis_cache" "this" {
  name                = var.name
  location            = var.location
  resource_group_name = var.resource_group_name
  capacity            = 0
  family              = "C"
  sku_name            = "Basic"
  minimum_tls_version = "1.2"
  enable_non_ssl_port = false
  tags                = var.tags

  redis_configuration {
    maxmemory_policy = "allkeys-lru"
  }
}
