# Evidence

Collected on 4 December 2026 in the AWS Academy lab account (`us-east-1`). Account IDs and the administrator's home IP address are blacked out in the screenshots.

| # | File | Shows | Requirement |
| --- | --- | --- | --- |
| 1 | [01_ecr_repository.png](01_ecr_repository.png) | ECR private repository `items-api` | AWS deployment (ECR) |
| 2 | [02_ec2_instance_details.png](02_ec2_instance_details.png) | Instance `MonolithicAppServer`: `t2.micro`, LabVPC, Public Subnet1, public IP, no IAM role | AWS deployment (EC2) |
| 3 | [03_security_group_inbound.png](03_security_group_inbound.png) | Inbound rules: SSH 22 and HTTP 80 (lab), TCP 8080 (added, administrator's IP only) | Security |
| 4 | [04_web_page_live.png](04_web_page_live.png) | Web page served from the instance on port 8080, items stored in MySQL | Working application |
| 5 | [05_docker_compose_ps.png](05_docker_compose_ps.png) | Both services running; `api` image pulled from ECR, `db` healthy, MySQL not published outside Docker | Two services |
| 6 | [curl_outputs_20261204T082335Z.txt](curl_outputs_20261204T082335Z.txt) | `test_api.sh` from the laptop against the AWS endpoint: **11 passed, 0 failed** | API tests, 4 CRUD operations |
| 7 | [06_resilience_test_8_passed.png](06_resilience_test_8_passed.png) | `resilience_test.sh` on the instance: data kept after container restart and recreate; database stopped gives `503`/`500`, restarted gives `200` with data intact: **8 passed, 0 failed** | Persistence, failure and recovery |
| 8 | [persistence_after_lab_restart_20261204T134159Z.txt](persistence_after_lab_restart_20261204T134159Z.txt) | Items created before the lab was ended are still returned after it restarted, at a new public IP | Persistence after restart |
| 9 | [07_api_access_logs.png](07_api_access_logs.png) | gunicorn access logs (`docker compose logs api`), including the shutdown and restart | Logs |
| 10 | [08_ec2_monitoring.png](08_ec2_monitoring.png) | EC2 Monitoring tab (CloudWatch, 1 day): CPU, network and CPU-credit metrics, with spikes at the image build and the lab restart | Monitoring |
| 11 | [09_blocked_from_other_network.jpeg](09_blocked_from_other_network.jpeg) | Phone on mobile data (4G): `ERR_CONNECTION_TIMED_OUT` on port 8080, because the security group admits only the administrator's IP | Security |
