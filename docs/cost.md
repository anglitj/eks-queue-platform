# Cost

Singapore (`ap-southeast-1`) prices in US dollars, checked on 23 Dec 2026.

| Item | Per hour |
|---|---|
| EKS control plane | 0.100 |
| 2 × t3.large, on-demand | 0.211 |
| 1 Spot worker node | about 0.05 |
| NAT gateway | 0.059, plus 0.059 per GB |
| **Total from Day 4** | **about 0.42** |

Disks and the NAT gateway's public address add about a cent. Left running for a month, this
would be roughly US$300. The database and load balancer come later.

## Measured

| Date | `make up` | `make down` | Time running |
|---|---|---|---|
