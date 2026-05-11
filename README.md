# DevOps Sandbox Platform

An internal orchestration platform that allows users to spin up isolated temporary environments, deploy applications, simulate outages, monitor health, and automatically tear them down when their TTL expires. Think of it as a miniature Heroku combined with chaos engineering functionality.

## Architecture

```text
                           ┌────────────────────┐
                           │     Users/API      │
                           └─────────┬──────────┘
                                     │
                                     ▼
                        ┌────────────────────────┐
                        │     Control API        │
                        │   FastAPI (Python)     │
                        └─────────┬──────────────┘
                                  │
                 ┌────────────────┼────────────────┐
                 │                │                │
                 ▼                ▼                ▼
      ┌────────────────┐ ┌────────────────┐ ┌────────────────┐
      │ create_env.sh  │ │ destroy_env.sh │ │ outage script  │
      └────────────────┘ └────────────────┘ └────────────────┘
                 │
                 ▼
      ┌─────────────────────────────┐
      │ Docker Engine + Networks    │
      └─────────────────────────────┘
                 │
                 ▼
      ┌─────────────────────────────┐
      │ Per-env Application         │
      │ Containers                  │
      └─────────────────────────────┘
                 │
                 ▼
      ┌─────────────────────────────┐
      │ Nginx Reverse Proxy         │
      │ Dynamic Route Registration  │
      └─────────────────────────────┘
                 │
                 ▼
      ┌─────────────────────────────┐
      │ Health Monitor (Python)     │
      │ Loki/Promtail Log Shipping  │
      └─────────────────────────────┘
```

## Prerequisites

- **Linux OS** (Ubuntu/Debian recommended)
- **Docker** and **Docker Compose**
- **Python 3.10+** (for API and health poller)
- **Make**
- **jq** and **curl**
- **bash**

## Quick Start

You can bring up the entire platform with one command:

```bash
# Set up Python virtual env for API dependencies (optional but recommended)
python3 -m venv venv
source venv/bin/activate
pip install -r platform/api/requirements.txt

# Start the platform
make up
```

## Demo Flow Commands

1. **Create an Environment:**
   ```bash
   make create
   # Prompts for name and TTL. It returns the URL e.g., http://env-xxxxx.localhost/
   ```

2. **Access Environment:**
   Visit `http://env-xxxxx.localhost/` in your browser. Note: ensure your OS resolves `.localhost` to `127.0.0.1` or simply use `curl -H "Host: env-xxxxx.localhost" http://localhost`.

3. **Check Health Status:**
   ```bash
   make health
   ```

4. **Simulate Outage:**
   ```bash
   make simulate ENV=env-xxxxx MODE=crash
   ```

5. **Observe Degradation:**
   Wait up to 90 seconds. Run `make health` again and watch the status turn to "degraded".

6. **Recover Environment:**
   ```bash
   make simulate ENV=env-xxxxx MODE=recover
   ```

7. **View Centralized Logs:**
   ```bash
   make logs ENV=env-xxxxx
   ```

8. **Auto Cleanup:**
   Wait for the TTL to expire. The background daemon will automatically destroy the environment.

9. **Teardown Platform:**
   ```bash
   make down
   # Or "make clean" to also wipe persistent state/logs completely.
   ```

## Known Limitations

- **Single VM Constraint**: The architecture bounds Nginx hot reloads, docker daemon capabilities, and disk memory pressure to a single machine.
- **Downtime on Massive Scalability**: Frequent Nginx reloads `nginx -s reload` can slightly delay request handling if creation/destruction occurs concurrently at very high frequencies.
- **DNS Resolution**: Using `.localhost` subdomain routing requires `.localhost` to resolve to `127.0.0.1` locally, which works on most Linux systems by default but may require explicit `/etc/hosts` entries if accessed remotely via IP.
