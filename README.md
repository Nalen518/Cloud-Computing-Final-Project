# Small Business Stock Tracker (Track B: Containers)

AWS Cloud Computing individual project. A small REST API that lets a small business owner create, read, update and delete stock items, each with a quantity and a reorder level.

- **Track:** B, Containers (EC2 + Docker + ECR)
- **Entity:** `Item` (one MySQL table, `items`)
- **Environment:** AWS Academy lab account (Lab Project: Microservices and CI/CD Pipeline Builder), region `us-east-1`

## Services

| Service | Image | Role |
| --- | --- | --- |
| `api` | Built from [`app/`](app/) (Python, Flask, gunicorn), pushed to Amazon ECR as `items-api` | REST API and web page (host port 8080 on AWS, 80 locally) |
| `db` | Official `mysql:8.4` | Stores the `items` table in a Docker volume; not exposed outside the Docker network |

Both run on one EC2 instance with Docker Compose ([`docker-compose.yml`](docker-compose.yml)).

## CRUD endpoints

| Operation | Method and path | Success | Errors |
| --- | --- | --- | --- |
| Create | `POST /items` | `201` | `400` |
| Read | `GET /items/{itemId}` | `200` | `404` |
| Update | `PUT /items/{itemId}` | `200` | `400`, `404` |
| Delete | `DELETE /items/{itemId}` | `204` | `404` |

Also: `GET /items` lists items (`?lowStock=true` for those at or below their reorder level), `GET /health` returns `200` when the API and database are up and `503` when the database is unreachable, and `GET /` serves the web page. Full details are in the [design brief](docs/design-brief.md).

## Web page

Opening the server address in a browser shows a folder-based stock directory served by the `api` container ([`app/static/index.html`](app/static/index.html)), modelled on small-business inventory apps such as Sortly:

- **Sidebar:** All items, Low stock, and one entry per folder (for example Kitchen, Packaging), each with a count.
- **Summary bar:** folders, items, total quantity and how many items need reordering in the current view.
- **Item list** with search, and a **detail panel** with −/+ buttons for quick stock adjustments, plus edit and delete.

It uses the same API, so it needs no extra service. Each item has an optional `folder` (default `Unsorted`).

## Run locally

Needs Docker Desktop.

```powershell
copy .env.example .env      # then change the passwords in .env
docker compose up -d --build
```

Then, in Git Bash:

```bash
API_URL=http://localhost bash scripts/test_api.sh   # expects 11 passed, 0 failed
python -m unittest discover -s tests                # validation unit tests
docker compose down
```

## Repository layout

```
Cloud-Computing-Final-Project/
├── README.md                    project overview, deployment and cleanup steps
├── docker-compose.yml           the two services (api, db)
├── .env.example                 settings template (.env is never committed)
├── .gitignore
├── app/                         items-api service
│   ├── app.py                   Flask REST API (CRUD, /health, web page)
│   ├── validation.py            input validation for Item
│   ├── Dockerfile               image pushed to Amazon ECR
│   ├── requirements.txt         Python dependencies
│   └── static/
│       └── index.html           folder-based stock directory web page
├── db/
│   └── init.sql                 creates the items table on first start
├── scripts/
│   ├── deploy_ec2.sh            installs Docker, builds and pushes the image, starts services
│   ├── test_api.sh              end-to-end API test, saves output to evidence/
│   └── resilience_test.sh       persistence and failure/recovery test (run on the instance)
├── tests/
│   └── test_validation.py       validation unit tests
├── docs/
│   ├── design-brief.md          design brief (report)
│   └── architecture.drawio.png  as-built architecture diagram (editable in draw.io)
└── evidence/                    AWS screenshots and test outputs
    └── README.md                index of the evidence files
```

## Deployed on AWS (as built)

| AWS service | Resource | Use |
| --- | --- | --- |
| Amazon EC2 | `MonolithicAppServer` (Ubuntu 20.04, `t2.micro`, LabVPC, Public Subnet1) | Runs both containers with Docker Compose |
| Amazon ECR | Private repository `items-api` (AES-256 encryption) | Stores the `api` image (`items-api:latest`) |
| VPC security group | The lab instance's group, plus one added rule: TCP 8080 from the administrator's IP | Admits API traffic only from the administrator |
| EC2 Instance Connect | Browser SSH (port 22) | Administration, no key pair stored |
| Amazon CloudWatch | EC2 **Monitoring** tab | CPU, network and status-check metrics |

Endpoint: `http://<instance public IP>:8080` (the public IP changes each time the lab starts).

**Why the deployment differs from the original plan.** The plan was a new `t3.small` instance with the `LabInstanceProfile` role and its own security group on port 80. The AWS Academy lab account used for this course denies `ec2:RunInstances` (in any VPC and for any instance type), `iam:PassRole` and `ec2:ModifyNetworkInterfaceAttribute`. The deployment therefore uses the lab's existing instance:

| Planned | As built | Reason and trade-off |
| --- | --- | --- |
| New instance `items-api-host`, `t3.small` | Lab instance `MonolithicAppServer`, `t2.micro` (1 GB) | Launching instances is denied. The deploy script adds 2 GB of swap and MySQL runs with performance-schema off (both containers use about 240 MB) |
| Port 80 | Port 8080 | The lab's own application already listens on 80 |
| Own security group `items-api-sg` | One rule added to the lab's group: TCP 8080 from the administrator's IP | Attaching another group is denied. The lab's existing rules (HTTP 80, SSH 22) are left unchanged |
| Instance role `LabInstanceProfile` for ECR | Lab session credentials in `~/.aws/credentials`, used only for the push and deleted afterwards | `iam:PassRole` is denied. The credentials are temporary (they expire with the lab session) and never enter Git |

### Deployment steps

1. **ECR:** create the private repository `items-api`.
2. **Security group:** on the instance's group, add an inbound rule: Custom TCP 8080 from **My IP**.
3. **Connect** to the instance with EC2 Instance Connect.
4. **Credentials (temporary):** paste the lab's **AWS Details > AWS CLI** block into `~/.aws/credentials`.
5. **Deploy:**

   ```bash
   git clone https://github.com/Nalen518/Cloud-Computing-Final-Project.git
   cd Cloud-Computing-Final-Project
   API_PORT=8080 bash scripts/deploy_ec2.sh
   rm -rf ~/.aws          # remove the session credentials
   ```

   The script installs Docker and Compose (with `dnf` or `apt`), adds swap on small instances, creates `.env` with random passwords, builds the `api` image, pushes it to ECR, starts both services and checks `/health`. On an instance with an IAM role, step 4 is not needed.
6. **Test** from your laptop (Git Bash):

   ```bash
   API_URL=http://<instance public IP>:8080 bash scripts/test_api.sh   # expects 11 passed, 0 failed
   ```

## Verification

| Test | How | Expected |
| --- | --- | --- |
| API (all CRUD routes and errors) | From the laptop: `API_URL=http://<public IP> bash scripts/test_api.sh` | `11 passed, 0 failed` |
| Persistence after restart | On the instance: `bash scripts/resilience_test.sh` (restarts the containers, then removes and recreates them; the volume is kept) | The test item is still returned |
| Persistence after instance stop and start | Create items on the web page, end the lab (the instance stops), start it again, open the new public IP | The items are still listed (Docker starts on boot and both services use `restart: unless-stopped`) |
| Failure and recovery | Same script: stops the `db` container, then starts it again | `/health` returns `503` and the API `500` while the database is down; both return `200` after it starts |
| Security | Open the page from another network (for example a phone on mobile data) | Connection times out: the security group allows port 8080 only from the administrator's IP |

Both scripts save their output to `evidence/`. Locally, run the resilience test with `DOCKER=docker bash scripts/resilience_test.sh`.

## Logs and monitoring

- **Application logs:** gunicorn writes one access-log line per request; view them on the instance with `sudo docker compose logs --tail 50 api` (and `db` for MySQL).
- **Instance metrics:** the EC2 console's **Monitoring** tab shows CloudWatch CPU, network and status-check metrics for the instance.
- **Health:** `GET /health` reports whether the database is reachable.

## Cleanup

- **Between sessions:** end the lab; the instance stops and the Docker volume and data are kept. On the next start the public IP changes, and the 8080 rule needs **My IP** again if your own address changed.
- **After grading:**
  1. On the instance: `cd ~/Cloud-Computing-Final-Project && sudo docker compose down -v` (removes the containers and the data volume), then `cd ~ && rm -rf Cloud-Computing-Final-Project`.
  2. Delete the ECR repository `items-api` (ECR > Repositories > Delete), including its images.
  3. Remove the 8080 rule from the instance's security group, and delete the unused groups `items-api-sg` and `items-api-sg-lab`.
  4. Check that `~/.aws` no longer exists on the instance and that no `.env`, keys or account IDs are in the Git repository or evidence screenshots.
  5. End the lab. The instance belongs to the lab and is not terminated by this project.

## Evidence

See [`evidence/README.md`](evidence/README.md) for the list of test outputs and screenshots.

## Status

- [x] Use case and data entity
- [x] API image, Docker Compose, tests (11/11 API checks, 8/8 resilience checks)
- [x] Design brief and architecture diagram (Track B)
- [x] Deployed on EC2 with the image in ECR
- [x] AWS evidence: API tests, persistence, failure/recovery, logs, security group
- [ ] Demo video
