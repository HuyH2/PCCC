resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}
resource "aws_iam_role" "release" {
  name = "pccc-github-release"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = { StringEquals = {
        "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
        "token.actions.githubusercontent.com:sub" = "repo:HuyH2@144602589/PCCC@1372785880:ref:refs/heads/main"
      } }
    }]
  })
}
resource "aws_ssm_document" "release" {
  name          = "PCCC-DeployRelease"
  document_type = "Command"
  content = jsonencode({
    schemaVersion = "2.2"
    parameters    = { revision = { type = "String", allowedPattern = "^[a-f0-9]{40}$" } }
    mainSteps = [{
      action = "aws:runShellScript", name = "deploy"
      inputs = { runCommand = ["python3 /usr/local/lib/pccc/deploy.py '{{ revision }}'"] }
    }]
  })
}
resource "aws_iam_role_policy" "release" {
  role = aws_iam_role.release.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["s3:PutObject", "s3:AbortMultipartUpload"], Resource = "${aws_s3_bucket.files.arn}/releases/ci/*" },
      { Effect = "Allow", Action = "ssm:SendCommand", Resource = [aws_ssm_document.release.arn, aws_instance.web.arn] },
      { Effect = "Allow", Action = "ssm:GetCommandInvocation", Resource = "*" }
    ]
  })
}
