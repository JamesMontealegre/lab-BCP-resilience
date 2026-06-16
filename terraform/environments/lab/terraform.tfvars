location               = "eastus2"
resource_group_name    = "rg-ntlc-resilience-lab"
environment            = "lab"
aks_kubernetes_version = "1.29"
aks_node_count         = 2
aks_vm_size            = "Standard_B2s"

# sql_admin_user y sql_admin_password se pasan via:
#   terraform apply -var="sql_admin_user=labadmin" -var="sql_admin_password=..."
# o via variables de entorno:
#   export TF_VAR_sql_admin_user="labadmin"
#   export TF_VAR_sql_admin_password="..."
