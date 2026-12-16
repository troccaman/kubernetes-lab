# Tells Terraform which providers (plugins) this folder needs.
terraform { 
    required_providers {
        local = {
            source = "hashicorp/local"
            version = "~> 2.5"
        }
    }
}

# A resource is something Terraform creates and keeps track of.
# Type: local_file (a file on this computer).
resource "local_file" "troccaman" {
    filename = "${path.module}/troccaman.txt"
    content = "Hello again!\n"
}

# An output prints a value after terraform apply.
output "file_path" {
    value = local_file.troccaman.filename
}