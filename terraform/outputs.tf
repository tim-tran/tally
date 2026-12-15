output "server_id" {
  value = aws_instance.tally.id
}

output "fixed_address" {
  value = aws_eip.tally.public_ip
}
