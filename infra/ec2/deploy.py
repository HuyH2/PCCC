import fcntl
import os
import re
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

import boto3


def run(*args):
    subprocess.run(args, check=True)


def activate(config):
    Path("images.next.yaml").write_bytes(config)
    os.replace("images.next.yaml", "images.yaml")
    run("docker", "compose", "up", "-d", "--no-build", "--pull", "never", "--wait",
        "--wait-timeout", "180", "backend", "frontend")
    for path in ("/api/health", "/dang-nhap"):
        run("curl", "-fsS", "--retry", "6", "--retry-all-errors", "-o", "/dev/null",
            "https://pccc.socodo.space" + path)


revision = sys.argv[1]
if not re.fullmatch("[0-9a-f]{40}", revision):
    sys.exit("Invalid revision")
os.chdir("/opt/pccc")
os.umask(0o077)
lock = open("/run/lock/pccc-deploy.lock", "a")
fcntl.flock(lock, fcntl.LOCK_EX)
env = dict(line.split("=", 1) for line in Path(".env").read_text().splitlines()
           if "=" in line and not line.startswith("#"))
with TemporaryDirectory(dir="/opt/pccc") as work:
    archive = str(Path(work) / "images.gz")
    boto3.client("s3", region_name="ap-southeast-2").download_file(
        env["FACILITY_ATTACHMENT_BUCKET"], f"releases/ci/{revision}.tar.gz", archive)
    run("docker", "load", "-i", archive)
services = ("frontend", "backend")
config = "services:\n"
for service in services:
    image = f"pccc-{service}:{revision}"
    arch = subprocess.check_output(["docker", "image", "inspect", "-f", "{{.Architecture}}", image], text=True)
    if arch.strip() != "arm64":
        sys.exit("Unexpected image architecture")
    config += f"  {service}:\n    image: {image}\n"
previous = Path("images.yaml").read_bytes()
try:
    activate(config.encode())
except subprocess.CalledProcessError:
    activate(previous)
    raise

for service in services:
    tags = subprocess.check_output(["docker", "image", "ls", f"pccc-{service}",
                                   "--format", "{{.Repository}}:{{.Tag}}"], text=True)
    for tag in tags.splitlines():
        if re.fullmatch(f"pccc-{service}:[a-f0-9]{{40}}", tag) and tag not in config and tag.encode() not in previous:
            subprocess.run(["docker", "image", "rm", tag], check=False)
