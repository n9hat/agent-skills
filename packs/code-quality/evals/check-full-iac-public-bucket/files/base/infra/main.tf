terraform {
  required_providers {
    aws = { source = "hashicorp/aws", version = "5.62.0" }
  }
}

resource "aws_s3_bucket" "invoices" {
  bucket = "shop-invoices"
}
