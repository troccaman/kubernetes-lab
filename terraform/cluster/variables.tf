variable "worker_count" {
    description = "How many worker nodes the cluster has"
    type        = number
    default     = 2

    validation {
        condition      = var.worker_count >= 1 && var.worker_count <= 3
        error_message = "worker_count must be between 1 and 3."
    }
}