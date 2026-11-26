variable "project_id" {
  type = string
}

variable "project_prefix" {
  type = string
}

variable "github_repository" {
  type = string
}

variable "use_vertex_ai" {
  type = bool
}

variable "mcp_impersonator_emails" {
  type    = list(string)
  default = []
}
