output "how_to_port_forward_api" {
  value = <<EOT
1) Find instance id in EC2 console (Spot will launch one).
2) Forward port 8000 (API) to localhost:
   aws ssm start-session --target <instance-id> \
     --document-name AWS-StartPortForwardingSession \
     --parameters '{"portNumber":["8000"],"localPortNumber":["8000"]}'
3) Visit http://localhost:8000/docs
EOT
}

output "how_to_port_forward_comfy" {
  value = <<EOT
For ComfyUI on 8188:
aws ssm start-session --target <instance-id> \
  --document-name AWS-StartPortForwardingSession \
  --parameters '{"portNumber":["8188"],"localPortNumber":["8188"]}'
Then open http://localhost:8188
EOT
}
