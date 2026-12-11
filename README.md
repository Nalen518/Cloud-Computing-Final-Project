# Small Business Stock Tracker: A Containerised Inventory API on AWS

**Part of the AWS Cloud Computing Course · Individual Project (Track B: Containers)**

Universitas Gadjah Mada (UGM)

| Name | Student ID |
| :--- | :--- |
| Nalen Raditya Sadewa | 24/536801/TK/59579 |

**Documentation, Deliverables, and Evidence**

| | |
| :--- | :--- |
| **Source code** (GitHub) | https://github.com/Nalen518/Cloud-Computing-Final-Project |
| **Design brief** (report) | [`docs/design-brief.md`](docs/design-brief.md) |
| **As-built architecture diagram** | [`docs/architecture.drawio.png`](docs/architecture.drawio.png) (editable in draw.io) |
| **Testing evidence** | [`evidence/README.md`](evidence/README.md) (screenshots and test outputs) |
| **Live endpoint** | `http://<instance public IP>:8080`, open only to the administrator's IP (the lab's public IP changes on every start) |

**Submission Package**

| Item | Where |
| :--- | :--- |
| **Git repository** (source code, commit history, dependency list, configuration) | [`app/`](app/), [`app/requirements.txt`](app/requirements.txt), [`docker-compose.yml`](docker-compose.yml), [`.env.example`](.env.example), [`scripts/`](scripts/) |
| **README + architecture** (as-built diagram, AWS services, API endpoints, deployment and cleanup) | [Section 2](#2-architecture--aws-services), [API endpoints](#api-endpoints), [Section 4](#4-quickstart--reproducibility) |
| **Testing evidence** (API responses, persistence, security, failure and recovery) | [Section 3](#3-verification--evidence-gallery), [`evidence/`](evidence/) |
| **Demo video** (3–5 minutes: working app, AWS Console walkthrough, design and trade-offs) | Submitted with the assignment (3:38) |

---

## 1. Project Overview

Many small businesses still track stock on paper or in a spreadsheet, so they find out an item has run out only when a customer asks for it. This project is a small cloud-hosted REST API, with a web page, that lets an owner create, read, update and delete stock items, each with a quantity and a reorder level, and list the items that need reordering.

- **Track:** B, Containers (Amazon EC2 + Docker + Amazon ECR)
- **Entity:** `Item` (one MySQL table, `items`)
- **Environment:** AWS Academy lab account (Lab Project: Microservices and CI/CD Pipeline Builder), region `us-east-1`

### Requirements Covered

| Requirement | How it is met |
| :--- | :--- |
| **4 CRUD operations, REST API** | `POST`, `GET`, `PUT`, `DELETE` on `/items` (Flask + gunicorn) |
| **Persistent data** | MySQL 8.4 in a named Docker volume; data survives container restarts and a full lab stop and start |
| **AWS endpoint** | Running on EC2 at `http://<public IP>:8080` |
| **Integration of two services** | `api` container (image in ECR) talks to the `db` container over the private Compose network |
| **IAM and security groups** | One inbound rule, TCP 8080 from the administrator's IP only; temporary lab credentials used once for the ECR push, then deleted |
| **No secrets in Git** | `.env` is git-ignored and created on the instance with random passwords |
| **Logs and monitoring** | gunicorn access logs (`docker compose logs`), CloudWatch metrics in the EC2 Monitoring tab, `/health` database check |
| **Tests** | API test (11/11), persistence after restart, failure and recovery (8/8), validation unit tests |

### API Endpoints

| Operation | Method and path | Success | Errors |
| :--- | :--- | :---: | :---: |
| Create | `POST /items` | `201` | `400` |
| Read | `GET /items/{itemId}` | `200` | `404` |
| Update | `PUT /items/{itemId}` | `200` | `400`, `404` |
| Delete | `DELETE /items/{itemId}` | `204` | `404` |
| List | `GET /items` (`?lowStock=true` for items at or below their reorder level) | `200` | |
| Health | `GET /health` (API and database) | `200` | `503` |
| Web page | `GET /` | `200` | |

Example item:

```json
{"itemId": "2a67ba2d-...", "name": "Milk", "folder": "Drinks", "quantity": 1, "unit": "L",
 "reorderLevel": 3, "createdAt": "2026-12-04T08:38:07Z", "updatedAt": "2026-12-04T08:38:07Z"}
```

Full field rules are in the [design brief](docs/design-brief.md).

---

## 2. Architecture & AWS Services

![As-built architecture](docs/architecture.drawio.png)

### Services

| Service | Image | Role |
| :--- | :--- | :--- |
| `api` | Built from [`app/`](app/) (Python, Flask, gunicorn), pushed to Amazon ECR as `items-api` | REST API and web page (host port 8080 on AWS, 80 locally) |
| `db` | Official `mysql:8.4` | Stores the `items` table in a Docker volume; not exposed outside the Docker network |

Both run on one EC2 instance with Docker Compose ([`docker-compose.yml`](docker-compose.yml)).

### AWS Resources (as built)

| AWS service | Resource | Use |
| :--- | :--- | :--- |
| **Amazon EC2** | `MonolithicAppServer` (Ubuntu 20.04, `t2.micro`, LabVPC, Public Subnet1) | Runs both containers with Docker Compose |
| **Amazon ECR** | Private repository `items-api` (AES-256 encryption) | Stores the `api` image (`items-api:latest`) |
| **VPC security group** | The lab instance's group, plus one added rule: TCP 8080 from the administrator's IP | Admits API traffic only from the administrator |
| **EC2 Instance Connect** | Browser SSH (port 22) | Administration, no key pair stored |
| **Amazon CloudWatch** | EC2 **Monitoring** tab | CPU, network and status-check metrics |

### Request Flow

```text
Browser / curl ──HTTP :8080──→ Security group (admin IP only) ──→ api container (:8000) ──→ db container (MySQL) ──→ Docker volume db-data
                                                                         ↑
                                                   Amazon ECR (items-api:latest), pulled on deploy
```

### Service Selection (Trade-offs)

| Track | Advantages for this project | Disadvantages for this project |
| :--- | :--- | :--- |
| A: EC2 + RDS MySQL | Familiar relational model | An always-on managed database adds cost and network setup for a near-idle workload |
| **B: EC2 + Docker + ECR (chosen)** | **Allowed by the lab account; the same containers run on a laptop and on EC2; ECR keeps the image private and versioned** | **One server to manage and patch; billed per hour even when idle (stopped between sessions)** |
| C: API Gateway + Lambda + DynamoDB | Pay per request; no server to manage | Blocked in the lab account (`dynamodb:CreateTable` denied, no CloudShell) |

### Planned vs. As Built

The plan was a new `t3.small` instance with the `LabInstanceProfile` role and its own security group on port 80. The lab account denies `ec2:RunInstances` (in any VPC and for any instance type), `iam:PassRole` and `ec2:ModifyNetworkInterfaceAttribute`, so the deployment uses the lab's existing instance:

| Planned | As built | Reason and trade-off |
| :--- | :--- | :--- |
| New instance `items-api-host`, `t3.small` | Lab instance `MonolithicAppServer`, `t2.micro` (1 GB) | Launching instances is denied. The deploy script adds 2 GB of swap and MySQL runs with performance-schema off (both containers use about 240 MB) |
| Port 80 | Port 8080 | The lab's own application already listens on 80 |
| Own security group `items-api-sg` | One rule added to the lab's group: TCP 8080 from the administrator's IP | Attaching another group is denied. The lab's existing rules (HTTP 80, SSH 22) are left unchanged |
| Instance role `LabInstanceProfile` for ECR | Lab session credentials in `~/.aws/credentials`, used only for the push and deleted afterwards | `iam:PassRole` is denied. The credentials are temporary (they expire with the lab session) and never enter Git |

### Web Page

Opening the server address in a browser shows a folder-based stock directory served by the `api` container ([`app/static/index.html`](app/static/index.html)):

- **Sidebar:** All items, Low stock, and one entry per folder (for example Kitchen, Drinks), each with a count.
- **Summary bar:** folders, items, total quantity and how many items need reordering.
- **Item list** with search, and a **detail panel** with −/+ buttons for quick stock adjustments, plus edit and delete.

---

## 3. Verification & Evidence Gallery

All evidence was collected on 4 December 2026 against the AWS deployment. Account IDs and the administrator's IP are blacked out. The full index is in [`evidence/README.md`](evidence/README.md).

| Live Web Page on EC2 (port 8080) | Both Services Running |
| :---: | :---: |
| ![Web page](evidence/04_web_page_live.png) | ![docker compose ps](evidence/05_docker_compose_ps.png) |
| **Resilience Test: 8 passed** | **ECR Repository `items-api`** |
| ![Resilience test](evidence/06_resilience_test_8_passed.png) | ![ECR](evidence/01_ecr_repository.png) |
| **Security Group Inbound Rules** | **EC2 Instance Details** |
| ![Security group](evidence/03_security_group_inbound.png) | ![EC2](evidence/02_ec2_instance_details.png) |
| **API Access Logs** | **CloudWatch Monitoring** |
| ![Logs](evidence/07_api_access_logs.png) | ![Monitoring](evidence/08_ec2_monitoring.png) |

### Summary of Tests

| Test | How | Result | Evidence |
| :--- | :--- | :--- | :--- |
| **API (all CRUD routes and errors)** | From the laptop: `API_URL=http://<public IP>:8080 bash scripts/test_api.sh` | **11 passed, 0 failed** | [`curl_outputs_20261204T082335Z.txt`](evidence/curl_outputs_20261204T082335Z.txt) |
| **Persistence after restart** | `bash scripts/resilience_test.sh` restarts the containers, then removes and recreates them (volume kept) | Test item still returned | [`06_resilience_test_8_passed.png`](evidence/06_resilience_test_8_passed.png) |
| **Persistence after lab stop and start** | Create items, end the lab, start it again, query the new public IP | All items still listed | [`persistence_after_lab_restart_20261204T134159Z.txt`](evidence/persistence_after_lab_restart_20261204T134159Z.txt) |
| **Failure and recovery** | The same script stops the `db` container, then starts it again | `/health` `503` and API `500` while down; both `200` after restart, data intact (**8 passed, 0 failed**) | [`06_resilience_test_8_passed.png`](evidence/06_resilience_test_8_passed.png) |
| **Security** | Open the page from a phone on mobile data | `ERR_CONNECTION_TIMED_OUT`: port 8080 admits only the administrator's IP | [`09_blocked_from_other_network.jpeg`](evidence/09_blocked_from_other_network.jpeg) |
| **Validation unit tests** | `python -m unittest discover -s tests` | 4 passed | [`tests/test_validation.py`](tests/test_validation.py) |

### Logs & Monitoring

- **Application logs:** gunicorn writes one access-log line per request; view them on the instance with `sudo docker compose logs --tail 50 api` (and `db` for MySQL).
- **Instance metrics:** the EC2 console's **Monitoring** tab shows CloudWatch CPU, network and status-check metrics.
- **Health:** `GET /health` reports whether the database is reachable.

---

## 4. Quickstart & Reproducibility

### 1. Run Locally (Docker Desktop)

```powershell
git clone https://github.com/Nalen518/Cloud-Computing-Final-Project.git
cd Cloud-Computing-Final-Project
copy .env.example .env      # then change the passwords in .env
docker compose up -d --build
```

Then, in Git Bash:

```bash
API_URL=http://localhost bash scripts/test_api.sh      # expects 11 passed, 0 failed
DOCKER=docker bash scripts/resilience_test.sh          # expects 8 passed, 0 failed
python -m unittest discover -s tests                   # validation unit tests
docker compose down
```

### 2. Deploy to AWS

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

### 3. Test the Deployment

```bash
API_URL=http://<instance public IP>:8080 bash scripts/test_api.sh   # from the laptop
bash scripts/resilience_test.sh                                     # on the instance
```

Both scripts save their output to `evidence/`.

### 4. Cleanup

- **Between sessions:** end the lab; the instance stops and the Docker volume and data are kept. On the next start the public IP changes, and the 8080 rule needs **My IP** again if your own address changed.
- **After grading:**
  1. On the instance: `cd ~/Cloud-Computing-Final-Project && sudo docker compose down -v` (removes the containers and the data volume), then `cd ~ && rm -rf Cloud-Computing-Final-Project`.
  2. Delete the ECR repository `items-api` (ECR > Repositories > Delete), including its images.
  3. Remove the 8080 rule from the instance's security group, and delete the unused groups `items-api-sg` and `items-api-sg-lab`.
  4. Check that `~/.aws` no longer exists on the instance and that no `.env`, keys or account IDs are in the repository or screenshots.
  5. End the lab. The instance belongs to the lab and is not terminated by this project.

---

## 5. Repository Structure

```text
Cloud-Computing-Final-Project/
├── app/                         # items-api service
│   ├── app.py                   # Flask REST API (CRUD, /health, web page)
│   ├── validation.py            # Input validation for Item
│   ├── Dockerfile               # Image pushed to Amazon ECR
│   ├── requirements.txt         # Python dependencies
│   └── static/
│       └── index.html           # Folder-based stock directory web page
├── db/
│   └── init.sql                 # Creates the items table on first start
├── scripts/
│   ├── deploy_ec2.sh            # Installs Docker, builds and pushes the image, starts services
│   ├── test_api.sh              # End-to-end API test, saves output to evidence/
│   └── resilience_test.sh       # Persistence and failure/recovery test (run on the instance)
├── tests/
│   └── test_validation.py       # Validation unit tests
├── docs/
│   ├── design-brief.md          # Design brief (report)
│   └── architecture.drawio.png  # As-built architecture diagram (editable in draw.io)
├── evidence/                    # AWS screenshots and test outputs (index in evidence/README.md)
├── docker-compose.yml           # The two services (api, db)
├── .env.example                 # Settings template (.env is never committed)
├── .gitignore
└── README.md
```

---

## 6. Author

| Author | Work |
| :--- | :--- |
| **Nalen Raditya Sadewa** | Design brief, API and web page, Docker and ECR packaging, EC2 deployment, testing and evidence, demo video |

---

## 7. License & Attribution

- **Cloud platform:** Amazon Web Services, via the AWS Academy lab environment.
- **Database image:** official [`mysql`](https://hub.docker.com/_/mysql) Docker image (MySQL 8.4).
- **Python libraries:** [Flask](https://flask.palletsprojects.com/), [gunicorn](https://gunicorn.org/), [PyMySQL](https://github.com/PyMySQL/PyMySQL).
- **Problem evidence sources:** listed in the [design brief](docs/design-brief.md), section 2.
