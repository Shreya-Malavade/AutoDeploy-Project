# Hello DevOps — Beginner Deployment Pipeline

A tiny end-to-end pipeline that:

1. Builds a Python web app (`Hello DevOps!` on port 8080) into a container with **podman**.
2. Pushes the image to **AWS ECR** (region `ap-south-1`).
3. Deploys it onto an **EC2** instance over SSH.
4. **Monitors** the app every 60 seconds and sends an **SNS** email alert if it goes down.

---

## Repo layout

```
auto-deploy/
├── app/
│   ├── app.py              # Flask "Hello DevOps!" app
│   ├── requirements.txt    # Python deps
│   └── Containerfile       # podman/docker build instructions
├── scripts/
│   ├── 00-aws-setup.sh     # one-time: create ECR repo + SNS topic
│   ├── 01-build-and-push.sh
│   ├── 02-deploy-ec2.sh
│   ├── 03-monitor.sh
│   └── run-all.sh          # convenience: 01 → 02 → 03
├── config.env              # all settings live here — edit this first
└── README.md
```

---

## Prerequisites (local machine)

- AWS CLI v2 configured (`aws configure`) with credentials that can use ECR, SNS, and STS.
- `podman` installed.
- An SSH key pair for EC2 (`.pem` file saved to `~/.ssh/hello-devops.pem`, mode 400).

## Prerequisites (EC2 instance)

Launch a small Amazon Linux 2023 EC2 instance in `ap-south-1` with:

- **Podman** + **AWS CLI** installed:
  ```bash
  sudo dnf install -y podman awscli
  ```
- An **IAM role** attached with the managed policy
  `AmazonEC2ContainerRegistryReadOnly` (lets it pull from ECR).
- A **security group** that allows inbound TCP **8080** from your IP (or `0.0.0.0/0` for testing).

---

## How to run

### 1. Edit `config.env`
Set `ALERT_EMAIL`, `EC2_HOST`, and `EC2_KEY` to match your setup.

### 2. One-time AWS setup
```bash
bash scripts/00-aws-setup.sh
```
Then **check your email** and click the SNS subscription confirmation link.

### 3. Build, push, deploy, monitor
```bash
bash scripts/run-all.sh
```

Or run each step individually:
```bash
bash scripts/01-build-and-push.sh   # build with podman + push to ECR
bash scripts/02-deploy-ec2.sh       # SSH to EC2, pull image, run container
bash scripts/03-monitor.sh          # health check every 60s
```

### 4. Verify
```bash
curl http://<EC2_HOST>:8080/
# → Hello DevOps!
```

To simulate a failure and trigger an SNS alert:
```bash
ssh -i ~/.ssh/hello-devops.pem ec2-user@<EC2_HOST> "sudo podman stop hello-devops"
```
Within 60 seconds, the monitor publishes to SNS and your inbox gets the alert.

---

## How the pieces fit together

```
┌──────────────┐  podman build   ┌──────────────┐  podman push  ┌────────┐
│ Local laptop │ ──────────────▶ │ Local image  │ ────────────▶ │  ECR   │
└──────────────┘                 └──────────────┘                └────┬───┘
                                                                     │
                            ssh + podman pull/run                    │
                                     ▼                               │
                              ┌─────────────┐                        │
                              │     EC2     │ ◀──────────────────────┘
                              │  port 8080  │
                              └──────┬──────┘
                                     │ /health every 60s
                                     ▼
                              ┌─────────────┐  publish on failure   ┌─────┐
                              │   monitor   │ ────────────────────▶ │ SNS │ ─▶ email
                              └─────────────┘                       └─────┘
```
