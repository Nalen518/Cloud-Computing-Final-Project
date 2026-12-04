# Small Business Stock Tracker (Track B: Containers)

AWS Cloud Computing individual project. A small REST API that lets a small business owner create, read, update and delete stock items, each with a quantity and a reorder level.

- **Track:** B, Containers (EC2 + Docker + ECR)
- **Entity:** `Item` (one MySQL table, `items`)
- **Environment:** AWS Academy lab account (Lab Project: Microservices and CI/CD Pipeline Builder), region `us-east-1`

## Services

| Service | Image | Role |
| --- | --- | --- |
| `api` | Built from [`app/`](app/) (Python, Flask, gunicorn), pushed to Amazon ECR as `items-api` | REST API on port 80 |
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
README.md
docker-compose.yml   the two services
.env.example         settings template (copy to .env, never commit .env)
app/                 items-api: app.py, validation.py, Dockerfile, requirements.txt
db/init.sql          creates the items table on first start
tests/               validation unit tests
scripts/deploy_ec2.sh  EC2 setup: Docker, image build and push to ECR, start services
scripts/test_api.sh  end-to-end API test, saves output to evidence/
scripts/resilience_test.sh  persistence and failure/recovery test (run on the instance)
docs/                design brief and architecture diagram
evidence/            AWS screenshots and test outputs
```

## Deployment plan (AWS)

Region `us-east-1`, AWS Academy lab account. Each step produces evidence for `evidence/`.

1. **ECR:** create the private repository `items-api`.
2. **Security group `items-api-sg`:** inbound HTTP 80 from your IP; SSH 22 from the EC2 Instance Connect range for `us-east-1` (`18.206.107.24/29`).
3. **EC2:** launch `items-api-host` with Amazon Linux 2023, `t3.small`, a public IP, `items-api-sg`, IAM instance profile `LabInstanceProfile`, and an encrypted 8 GB gp3 volume.
4. **Connect** with EC2 Instance Connect, then on the instance:

   ```bash
   sudo dnf install -y git
   git clone https://github.com/Nalen518/Cloud-Computing-Final-Project.git
   cd Cloud-Computing-Final-Project
   bash scripts/deploy_ec2.sh
   ```

   The script installs Docker and Compose, creates `.env` with random passwords, builds the `api` image, pushes it to ECR, starts both services and checks `/health`.
5. **Test** from your laptop (Git Bash):

   ```bash
   API_URL=http://<instance public IP> bash scripts/test_api.sh   # expects 11 passed, 0 failed
   ```

6. **Verify** on the instance (see Verification below).

## Verification

| Test | How | Expected |
| --- | --- | --- |
| API (all CRUD routes and errors) | From the laptop: `API_URL=http://<public IP> bash scripts/test_api.sh` | `11 passed, 0 failed` |
| Persistence after restart | On the instance: `bash scripts/resilience_test.sh` (restarts the containers, then removes and recreates them; the volume is kept) | The test item is still returned |
| Persistence after EC2 reboot | Create an item on the web page, reboot the instance in the console, open the new public IP | The item is still listed (Docker starts on boot and both services use `restart: unless-stopped`) |
| Failure and recovery | Same script: stops the `db` container, then starts it again | `/health` returns `503` and the API `500` while the database is down; both return `200` after it starts |
| Security | Open the page from another network (for example a phone on mobile data) | Connection times out: the security group allows port 80 only from the administrator's IP |

Both scripts save their output to `evidence/`. Locally, run the resilience test with `DOCKER=docker bash scripts/resilience_test.sh`.

## Logs and monitoring

- **Application logs:** gunicorn writes one access-log line per request; view them on the instance with `sudo docker compose logs --tail 50 api` (and `db` for MySQL).
- **Instance metrics:** the EC2 console's **Monitoring** tab shows CloudWatch CPU, network and status-check metrics for `items-api-host`.
- **Health:** `GET /health` reports whether the database is reachable.

## Cleanup

- **Between sessions:** stop the instance (EC2 > Instances > Stop). The EBS volume and the data are kept; the public IP changes on the next start, so update the security group if your own IP changed.
- **After grading:**
  1. Terminate `items-api-host` (this deletes its encrypted volume and the data).
  2. Delete the ECR repository `items-api` (ECR > Repositories > Delete), including its images.
  3. Delete the security group `items-api-sg`.
  4. Check that no `.env`, keys or account IDs are in the Git repository or evidence screenshots.

Running cost is about $0.03 per hour (instance and public IP) plus about $0.64 per month for the stopped volume; see the cost estimate in the [design brief](docs/design-brief.md).

## Status

- [x] Use case and data entity
- [x] API image, Docker Compose, tests (passing locally: 11/11 API checks)
- [x] Design brief and architecture diagram (Track B)
- [x] Deployment script and plan
- [ ] Deployed to EC2 with the image in ECR
- [ ] AWS evidence (API, persistence, failure/recovery, security, logs)
