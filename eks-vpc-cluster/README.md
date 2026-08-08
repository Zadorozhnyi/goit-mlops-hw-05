# VPC + EKS with Terraform

Two configs. `vpc/` builds the network, `eks/` builds the cluster on top of it.
They don't call each other. `eks/` reads the VPC state file instead.

```
eks-vpc-cluster/
├── vpc/     main.tf variables.tf outputs.tf terraform.tf backend.tf
├── eks/     main.tf variables.tf outputs.tf terraform.tf backend.tf data.tf
└── README.md
```

## Before you start

Terraform 1.10+, AWS CLI v2, kubectl. The backend uses `use_lockfile`, so no
DynamoDB table is needed, but it does need Terraform 1.10.

Create the state bucket first. Terraform won't create its own backend:

```bash
aws s3api create-bucket --bucket mlops-tfstate-goit-121861012741 --region us-east-1
aws s3api put-bucket-versioning --bucket mlops-tfstate-goit-121861012741 \
  --versioning-configuration Status=Enabled
```

Versioning saved me once already when I broke a state file, so I turn it on.

The bucket name is in three files: `vpc/backend.tf`, `eks/backend.tf`,
`eks/data.tf`. The region is in four places. If they don't match you get a
"state not found" error that tells you nothing. Everything here is us-east-1.

## Running it

VPC first:

```bash
cd vpc
terraform init
terraform apply
```

10.0.0.0/16 across 3 AZs. Public subnets 10.0.101-103.0/24, private
10.0.1-3.0/24, one IGW, one NAT.

Note `single_nat_gateway = true`. Default is one NAT per AZ, so 3 AZs means 3
NAT gateways at 0.045/hr each. Easy money to burn for no reason.

Then EKS:

```bash
cd ../eks
terraform init
terraform apply
```

Control plane ~15 min, node groups ~5 more.

```bash
aws eks update-kubeconfig --region us-east-1 --name mlops-eks
kubectl get nodes
```

3 nodes Ready: 2 cpu, 1 gpu. To see which is which:

```bash
kubectl get nodes -L workload -L eks.amazonaws.com/nodegroup
```

Nodes are in private subnets, out through NAT. API endpoint is public so
kubectl works from my laptop without a VPN.

## Node groups

`cpu-nodes`: 2 nodes, 1-3. `gpu-nodes`: 1 node, 1-2, label `workload=gpu`,
taint `nvidia.com/gpu=true:NoSchedule`.

Both are t3.small. Two reasons.

A g4dn.xlarge is ~10x the price and I don't need a real GPU to show workload
isolation. That's what the taint does: nothing lands on `gpu-nodes` unless it
tolerates `nvidia.com/gpu`. Change `var.gpu_node_group.instance_types` to a
g4dn and it's a real GPU pool, nothing else changes.

The second reason is dumber. This account is on Free Tier and EC2 blocks
everything else:

```
InvalidParameterCombination - The specified instance type is not eligible for Free Tier.
```

I had t3.medium at first. Terraform gave me nothing, the node group just said
CREATING for 15 minutes. The ASG was failing, and that only shows up here:

```bash
aws autoscaling describe-scaling-activities --auto-scaling-group-name <asg>
```

What's allowed in us-east-1: t3.micro, t3.small, t4g.micro, t4g.small,
c7i-flex.large, m7i-flex.large. Check first:

```bash
aws ec2 describe-instance-types --filters Name=free-tier-eligible,Values=true \
  --query 'InstanceTypes[].InstanceType'
```

## Add-ons

Don't delete the `addons` block in `eks/main.tf`. Module v21 doesn't install
default add-ons. Without it kube-system comes up empty: no vpc-cni, no
kube-proxy, no coredns. Nodes join, then sit at NotReady because there's no pod
network, and the node group never finishes. Looks exactly like a networking bug
and it isn't.

`vpc-cni` has `before_compute = true` so it exists before nodes register.

After any apply:

```bash
kubectl get pods -n kube-system
```

Empty means stop and fix.

## Destroy

EKS first, then VPC:

```bash
cd eks && terraform destroy
cd ../vpc && terraform destroy
```

Wrong order leaves ENIs and security groups Terraform doesn't track anymore.
Then you delete them by hand while the NAT keeps billing.

The state bucket isn't in Terraform so it survives. Keep it, next assignment
uses it.

## Cost

Control plane 0.10/hr, NAT 0.045/hr + traffic, t3.small 0.021/hr each. Apply,
screenshots, destroy: about an hour, under a dollar.

Watch the Kubernetes version. Extended support costs 0.60/hr for the control
plane instead of 0.10. I'm on 1.35, standard support until March 2027.

```bash
aws eks describe-cluster-versions
```

Set a billing alarm before the first apply.

## Screenshots

`../screenshots/`: cluster Active, both node groups, VPC resource map, and
`kubectl get nodes` on the live cluster.
