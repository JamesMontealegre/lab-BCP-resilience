variable "namespace_name" {
  type = string
}

variable "eventhub_name" {
  type = string
}

variable "consumer_group_name" {
  type    = string
  default = "lab-account-order-group"
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
