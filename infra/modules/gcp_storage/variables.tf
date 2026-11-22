variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "project_prefix" {
  type = string
}

variable "environment" {
  type = string
}

variable "labels" {
  type = map(string)
}

variable "allowed_cors_origins" {
  type = list(string)
}

variable "backend_sa_email" {
  type = string
}
