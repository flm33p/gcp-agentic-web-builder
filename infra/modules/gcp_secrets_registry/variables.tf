variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "project_prefix" {
  type = string
}

variable "labels" {
  type = map(string)
}

variable "backend_sa_email" {
  type = string
}

variable "github_sa_email" {
  type = string
}
