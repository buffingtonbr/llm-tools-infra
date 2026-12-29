variable "subscription_id" {
  type        = string
  description = "Azure subscription ID"
  default     = "05e9015f-a93d-474b-8268-537f5e11f479" # Visual Studio Enterprise
}

variable "tenant_id" {
  type        = string
  description = "Azure AD tenant ID"
  default     = "3086d9de-9316-49d0-a285-eefe8183cbec"
}

variable "location" {
  type    = string
  default = "eastus"
}

variable "rg_name" {
  type    = string
  default = "rg-llm-tools"
}

variable "search_service_name" {
  type    = string
  default = "llm-tools-search"
}

variable "storage_account_name" {
  type    = string
  default = "llmtoolsstor"
}

variable "transcripts_container" {
  type    = string
  default = "transcripts"
}

variable "openai_account_name" {
  type        = string
  description = "Globally unique Cognitive Services account name."
  default     = "llm-tools-openai-bb"
}

variable "foundry_account_name" {
  type        = string
  description = "Globally unique Microsoft Foundry (AIServices) account name."
  default     = "llm-tools-foundry-bb"
}

variable "alert_email" {
  type        = string
  description = "Email for budget alerts."
  default     = "bbuffington@microsoft.com"
}

variable "monthly_budget_amount" {
  type    = number
  default = 150
}

variable "current_user_object_id" {
  type        = string
  description = "AAD object ID of the user running TF (gets data-plane RBAC). Empty = autodetect."
  default     = ""
}

variable "ci_service_principal_object_id" {
  type        = string
  description = "Entra object ID of the governed GitHub Actions OIDC service principal for Key Vault certificate provisioning."
  default     = ""
}

variable "github_app_id" {
  type        = string
  description = "Numeric ID of the GitHub App used by the Copilot CI runner."
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]+$", var.github_app_id))
    error_message = "github_app_id must contain only digits."
  }
}

variable "github_app_installation_id" {
  type        = string
  description = "Numeric installation ID of the GitHub App on buffingtonbr/Copilot."
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]+$", var.github_app_installation_id))
    error_message = "github_app_installation_id must contain only digits."
  }
}

variable "ci_runner_image" {
  type        = string
  description = "Digest-pinned Copilot CI runner image in acrmcpbbuf."
  nullable    = false

  validation {
    condition     = can(regex("^acrmcpbbuf\\.azurecr\\.io/copilot-ci-runner@sha256:[0-9a-f]{64}$", var.ci_runner_image))
    error_message = "ci_runner_image must be acrmcpbbuf.azurecr.io/copilot-ci-runner@sha256: followed by a 64-digit lowercase hex digest."
  }
}
