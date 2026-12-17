# Cloud Classroom • temporary Moodle demonstration

This demo runs Moodle 4.5, PHP, Apache and PostgreSQL on a single Ubuntu 24.04 t3.small in Stockholm. One encrypted 10 GB root disk holds both the files and database. A dedicated security group opens TCP 80 for certificate validation and redirect, and TCP 443 for HTTPS. There is no SSH key, public database port, instance IAM role, domain purchase, load balancer or NAT gateway.

## Launch the demo

Check your AWS plan, remaining credits and regional eligibility first. The installer accepts the Let's Encrypt subscriber agreement and Moodle license. Use sample data only.

1. Download [demo.yaml](demo.yaml). In CloudFormation, select Stockholm (`eu-north-1`), create a stack with the uploaded template and name it `moodle-classroom-demo`.
2. Set **Network** to the default VPC and **PublicSubnet** to a subnet in that VPC with a route to an internet gateway. For **Ubuntu**, select an eligible Canonical Ubuntu Server 24.04 LTS x86-64 AMI in Stockholm.
3. Review the resources and create the stack. The template creates one instance and one security group. No other templates or GitHub Actions secrets are required.
4. Open the **Node** instance from the stack outputs. In EC2, choose **Actions → Monitor and troubleshoot → Get system log**. Wait for `DEMO login verified`. CloudFormation can finish before Moodle is ready.

## Visit as a guest

Use the stack's Site output while the instance is running. Look for the course **AWS fundamentals · A Moodle deployment**. It uses guest access and fictional data. The installer generates a random administrator password on the host and discards it. No administrator credentials are included in these files. Do not enter real credentials or upload private data.

The Stockholm deployment created the course and passed a local HTTPS login-form check with certificate validation. An external check confirmed the HTTP redirect but encountered a certificate mismatch. Public guest access remains unverified. If your browser shows a certificate warning, stop and check the instance address and certificate.

## Lifetime and costs

The first boot schedules a transient systemd poweroff timer for 110 minutes. The instance is configured to terminate on operating-system shutdown, deleting its volume. Do not reboot or stop and restart this instance. Doing so can cancel the timer or change the address. When the instance terminates, the IP can be assigned to someone else. Never reuse an expired link.

The CloudFormation record and security group can remain after the server self-terminates. To retire the entire demo early or clean up those entries later, delete only the moodle-classroom-demo stack in eu-north-1. Confirm that its instance has terminated and its disk has been removed. The main Moodle project uses a different architecture.

An estimate for two hours with one public IPv4 address is about USD 0.06 before additional traffic or other usage. This is a consumption estimate, not a billing cap. Check your Free Plan eligibility and remaining credits before each launch.

## Files

- demo.yaml is the standalone CloudFormation template. It needs a default VPC, a public subnet in it and a Free Plan eligible Canonical Ubuntu 24.04 x86-64 AMI.
- bootstrap.sh installs the software and sample lesson, requests an IP certificate from Let's Encrypt and checks the login form locally with certificate verification.
- Run `bash demo/build.sh` from the repository root after changing header.txt or bootstrap.sh. Use `bash demo/build.sh --check` to check the generated template without changing it. Both commands use cfn-lint from [requirements.txt](../requirements.txt).
