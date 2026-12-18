variable "replicas" {
    description = "How many web Pods to run"
    type        = number
    default     = 2

    validation {
        condition     = var.replicas >= 1 && var.replicas <= 5
        error_message = "replicas must be between 1 and 5."
    }
}

variable "image" {
    description = "Container image for the web server"
    type        = string
    default     = "nginx:stable-alpine"
}