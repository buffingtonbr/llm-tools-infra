# Ephemeral GitHub Actions runner for buffingtonbr/Copilot.
locals {
  ci_runner_name       = "copilot-ci-runner"
  ci_runner_owner      = "buffingtonbr"
  ci_runner_repo       = "Copilot"
  ci_runner_label      = "copilot-aca"
  ci_runner_app_key    = "github-runner-app-key"
  ci_runner_jit_config = "/shared/jitconfig"
  ci_runner_volume_mount = {
    volumeName = "shared"
    mountPath  = "/shared"
  }
}

resource "azurerm_resource_group" "ci_runner" {
  name     = "rg-copilot-ci"
  location = "eastus2"

  tags = {
    project = "copilot"
    purpose = "ci"
    owner   = "brian"
    managed = "terraform"
  }
}

resource "azurerm_container_app_environment" "ci_runner" {
  name                = "cae-copilot-ci"
  resource_group_name = azurerm_resource_group.ci_runner.name
  location            = azurerm_resource_group.ci_runner.location
  logs_destination    = "azure-monitor"

  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }

  tags = azurerm_resource_group.ci_runner.tags
}

resource "azurerm_monitor_diagnostic_setting" "ci_runner" {
  name                           = "diag-copilot-ci"
  target_resource_id             = azurerm_container_app_environment.ci_runner.id
  log_analytics_workspace_id     = data.azurerm_log_analytics_workspace.monitoring.id
  log_analytics_destination_type = "Dedicated"

  enabled_log {
    category = "ContainerAppConsoleLogs"
  }

  enabled_log {
    category = "ContainerAppSystemLogs"
  }
}

resource "azurerm_user_assigned_identity" "ci_runner" {
  name                = "id-copilot-ci-runner"
  resource_group_name = azurerm_resource_group.ci_runner.name
  location            = azurerm_resource_group.ci_runner.location

  tags = azurerm_resource_group.ci_runner.tags
}

# Look up only the ARM resource, not the registry's admin credentials.
data "azurerm_resources" "ci_runner_registry" {
  name                = "acrmcpbbuf"
  resource_group_name = "rg-mcp-personal"
  type                = "Microsoft.ContainerRegistry/registries"
}

resource "azurerm_role_assignment" "ci_runner_acr_pull" {
  scope                = data.azurerm_resources.ci_runner_registry.resources[0].id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.ci_runner.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "ci_runner_app_key" {
  scope                = "${azurerm_key_vault.personal.id}/secrets/${local.ci_runner_app_key}"
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.ci_runner.principal_id
  principal_type       = "ServicePrincipal"
}

resource "time_sleep" "wait_ci_runner_rbac" {
  create_duration = "60s"

  triggers = {
    acr_pull = azurerm_role_assignment.ci_runner_acr_pull.id
    app_key  = azurerm_role_assignment.ci_runner_app_key.id
  }
}

resource "azapi_resource" "ci_runner" {
  type      = "Microsoft.App/jobs@2025-01-01"
  name      = local.ci_runner_name
  parent_id = azurerm_resource_group.ci_runner.id
  location  = azurerm_resource_group.ci_runner.location
  tags      = azurerm_resource_group.ci_runner.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.ci_runner.id]
  }

  body = {
    properties = {
      environmentId       = azurerm_container_app_environment.ci_runner.id
      workloadProfileName = "Consumption"
      configuration = {
        triggerType       = "Event"
        replicaTimeout    = 1800
        replicaRetryLimit = 0

        # Only the ACA platform can use this identity, not either container.
        identitySettings = [{
          identity  = azurerm_user_assigned_identity.ci_runner.id
          lifecycle = "None"
        }]
        registries = [{
          server   = "acrmcpbbuf.azurecr.io"
          identity = azurerm_user_assigned_identity.ci_runner.id
        }]
        secrets = [{
          name        = local.ci_runner_app_key
          keyVaultUrl = "${trimsuffix(azurerm_key_vault.personal.vault_uri, "/")}/secrets/${local.ci_runner_app_key}"
          identity    = azurerm_user_assigned_identity.ci_runner.id
        }]
        eventTriggerConfig = {
          parallelism            = 1
          replicaCompletionCount = 1
          scale = {
            minExecutions   = 0
            maxExecutions   = 3
            pollingInterval = 30
            rules = [{
              name = "github-runner"
              type = "github-runner"
              metadata = {
                owner                     = local.ci_runner_owner
                runnerScope               = "repo"
                repos                     = local.ci_runner_repo
                labels                    = local.ci_runner_label
                noDefaultLabels           = "true"
                targetWorkflowQueueLength = "1"
                applicationID             = var.github_app_id
                installationID            = var.github_app_installation_id
              }
              auth = [{
                triggerParameter = "appKey"
                secretRef        = local.ci_runner_app_key
              }]
            }]
          }
        }
      }
      template = {
        initContainers = [{
          name    = "register"
          image   = var.ci_runner_image
          command = ["python3", "/opt/ci-runner/register.py"]
          env = [
            { name = "APP_ID", value = var.github_app_id },
            { name = "APP_INSTALLATION_ID", value = var.github_app_installation_id },
            { name = "APP_PRIVATE_KEY", secretRef = local.ci_runner_app_key },
            { name = "RUNNER_REPOSITORY", value = "${local.ci_runner_owner}/${local.ci_runner_repo}" },
            { name = "RUNNER_LABELS", value = local.ci_runner_label },
            { name = "RUNNER_JITCONFIG_FILE", value = local.ci_runner_jit_config },
          ]
          resources    = { cpu = 0.25, memory = "0.5Gi" }
          volumeMounts = [local.ci_runner_volume_mount]
        }]
        containers = [{
          name         = "runner"
          image        = var.ci_runner_image
          command      = ["/opt/ci-runner/run-job.sh"]
          env          = [{ name = "RUNNER_JITCONFIG_FILE", value = local.ci_runner_jit_config }]
          resources    = { cpu = 2, memory = "4Gi" }
          volumeMounts = [local.ci_runner_volume_mount]
        }]
        volumes = [{
          name        = local.ci_runner_volume_mount.volumeName
          storageType = "EmptyDir"
        }]
      }
    }
  }

  depends_on = [time_sleep.wait_ci_runner_rbac]
}

# Keep the existing calendar-month budget; this alert follows the billing cycle.
resource "azurerm_consumption_budget_subscription" "billing_month" {
  name            = "billing-month"
  subscription_id = data.azurerm_subscription.current.id
  amount          = var.monthly_budget_amount
  time_grain      = "BillingMonth"

  time_period {
    start_date = "2027-01-01T00:00:00Z"
  }

  notification {
    enabled        = true
    threshold      = 80
    operator       = "GreaterThan"
    contact_emails = [var.alert_email]
  }
}
