terraform {
  backend "azurerm" {
    resource_group_name  = "rg-ntlc-resilience-lab-tfstate"
    storage_account_name = "stntlclabtfstate"
    container_name       = "tfstate"
    key                  = "resilience-lab.tfstate"
  }
}
