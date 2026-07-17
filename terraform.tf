terraform {
  required_version = ">= 1.11, < 2.0"

  backend "azurerm" {
    use_azuread_auth = true
    # Provide the remaining settings via -backend-config, e.g.:
    #   resource_group_name  = "rg-tfstate"
    #   storage_account_name = "sttfstate"
    #   container_name       = "tfstate"
    #   key                  = "azure-database-mysql.tfstate"
  }

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.4"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
  }
}

provider "azurerm" {
  features {}
}

provider "azapi" {}
