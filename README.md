# Moodle on AWS

**Zwe Khant Lwin** · Haaga-Helia University of Applied Sciences · Practical IaC Deployment

How can a Moodle server be replaced without losing course uploads? This project separates replaceable application instances from persistent files and database records. A [CloudFormation parent](master-stack/main.yaml) coordinates ten component templates in Stockholm.

## Two ways to run Moodle

| | [Free Plan demo](demo/README.md) | [Multi-stack architecture](docs/runbook.md) |
|---|---|---|
| Purpose | Explore a five-minute guest lesson on AWS | Study how to replace application nodes while keeping course data |
| Resources | One public EC2 instance with local PostgreSQL and encrypted storage | Private Auto Scaling nodes, ALB, EFS and RDS |
| Lifetime | Scheduled to terminate after 110 minutes, including setup | Runs until explicitly removed and incurs ongoing charges |
| Validation | Deployed in Stockholm. Course created and login form verified on the host. | Offline infrastructure checks and a simulated recovery drill |

**[Explore the demo](demo/README.md)** · [Standalone CloudFormation template](demo/demo.yaml) · [Guest lesson source](demo/bootstrap.sh)

The demo consumes AWS credits. It generates a temporary address for each deployment. The GitHub Actions deployment job targets the multi-stack architecture only.

## Multi-stack architecture

![Moodle reference architecture](docs/architecture.svg)

**Validation status** — The redesigned stack has been checked offline. The [original deployment](screenshots/cloudformation-stacks.png), [homepage](screenshots/moodle-home.png) and [login](screenshots/moodle-login.png) document the earlier five-stack exercise. Deployment time, availability, recovery time and throughput for this revision remain unmeasured.

## Three engineering decisions

1. **Keep the application address stable.** Route 53 points to an HTTPS load balancer. Its target group exists before the private Auto Scaling group joins it. The [web template](task07-ec2-moodle/main.yaml) receives the RDS endpoint directly from the database stack. Systems Manager replaces the SSH bastion.
2. **Coordinate simultaneous starts.** Nodes mount shared EFS data, lock installation and publish a completion marker. CloudFormation waits for bootstrap signals. A dedicated database user serves Moodle. RDS manages the master secret. The fleet still has access to bootstrap secrets, a privilege to isolate in a one-time installer before production.
3. **Make failures reproducible.** [Contract tests](scripts/check.py) inspect parameters, export dependencies, ingress, dashboard dimensions and shell syntax. A [local recovery drill](scripts/drill.py) runs the archive script with a simulated S3 destination, checks retry and duplicate handling and restores a sample file.

## Verify without AWS

Use Python 3.12 on Linux with Bash, flock and GNU tar. Run from the repository root.

~~~bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
bash scripts/check.sh
~~~

[Deployment and recovery runbook](docs/runbook.md) · [GitHub Actions](.github/workflows/infra.yml) · [Diagram source](docs/architecture.dot)

## Multi-stack availability and cost

The development profile runs one t3.medium, one Single-AZ db.t3.micro and one NAT gateway. Increasing the minimum to two nodes and enabling Multi-AZ RDS improves redundancy. The single NAT gateway remains a dependency for outbound access during replacement. The 55% CPU target can expand the fleet to four nodes. This design does not guarantee uninterrupted service.

Use the [AWS calculator](https://calculator.aws/) with Stockholm prices. For 730 hours the baseline includes 730 EC2 hours, 730 RDS hours, 730 ALB hours, 730 NAT hours, 24 GB of EBS per node and 20 GB of database storage. Two continuously running nodes add 730 EC2 hours and 24 GB of EBS. Include ALB capacity units, public IPv4, NAT processing, DNS, cross-zone traffic, EFS, S3 versions, snapshots, monitoring and secrets. Set an AWS Budget before launch.
