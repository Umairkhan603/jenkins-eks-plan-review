terraform {
  required_version = "= 1.9.8"
  backend "local" {
    path = ".private/review-09.tfstate"
  }
}

variable "review" {
  type = object({
    commit       = string
    graph_sha256 = string
    cluster      = string
    workers      = number
    changes      = number
  })
  validation {
    condition = (
      can(regex("^[a-f0-9]{40}$", var.review.commit)) &&
      can(regex("^[a-f0-9]{64}$", var.review.graph_sha256)) &&
      var.review.cluster == "stockroom-review-09" &&
      var.review.workers == 2 && var.review.changes > 0
    )
    error_message = "Only the two-worker review environment may be recorded."
  }
}

# This root records an approved mock plan. It has no external providers.
resource "terraform_data" "review" {
  input = var.review
}

output "record" {
  value = terraform_data.review.output
}
