import os
import json
import subprocess
import urllib.request
import urllib.error
import urllib.parse
import time
from typing import Optional
from fastapi import APIRouter, HTTPException
from pydantic import BaseModel

def get_env_var(key, default):
    val = default
    env_path = "../../.env"
    if os.path.exists(env_path):
        with open(env_path) as envf:
            for line in envf:
                if line.startswith(f"{key}="):
                    val = line.strip().split("=", 1)[1]
    return val

router = APIRouter(prefix="/envs", tags=["Environments"])

class CreateEnvRequest(BaseModel):
    name: str
    ttl: Optional[int] = None

class OutageRequest(BaseModel):
    mode: str

@router.post("")
def create_environment(req: CreateEnvRequest):
    default_ttl = get_env_var("DEFAULT_TTL", "1800")
    ttl = req.ttl if req.ttl is not None else int(default_ttl)
    try:
        result = subprocess.run(
            ["bash", "../create_env.sh", req.name, str(ttl)],
            capture_output=True, text=True, check=True
        )
        return {"message": "Environment creation triggered", "output": result.stdout}
    except subprocess.CalledProcessError as e:
        raise HTTPException(status_code=500, detail=f"Creation failed: {e.stderr}")

@router.get("")
def list_environments():
    envs = []
    envs_dir = "../../envs"
    now = int(time.time())
    if os.path.exists(envs_dir):
        for filename in os.listdir(envs_dir):
            if filename.endswith(".json"):
                with open(os.path.join(envs_dir, filename), "r") as f:
                    env_data = json.load(f)
                    created_at = env_data.get("created_at", now)
                    ttl = env_data.get("ttl", int(get_env_var("DEFAULT_TTL", "1800")))
                    env_data["ttl_remaining"] = max(0, (created_at + ttl) - now)
                    envs.append(env_data)
    return {"environments": envs}

@router.delete("/{env_id}")
def destroy_environment(env_id: str):
    try:
        result = subprocess.run(
            ["bash", "../destroy_env.sh", env_id],
            capture_output=True, text=True, check=True
        )
        return {"message": "Environment destroyed", "output": result.stdout}
    except subprocess.CalledProcessError as e:
        raise HTTPException(status_code=500, detail=f"Destruction failed: {e.stderr}")

@router.get("/{env_id}/logs")
def get_logs(env_id: str):
    query = f'{{env="{env_id}"}}'
    loki_port = get_env_var("LOKI_PORT", "3100")
    loki_url = f'http://localhost:{loki_port}/loki/api/v1/query_range?query={urllib.parse.quote(query)}'
    try:
        req = urllib.request.Request(loki_url)
        with urllib.request.urlopen(req, timeout=5) as res:
            data = json.loads(res.read().decode())
        
        logs = []
        for result in data.get('data', {}).get('result', []):
            for val in result.get('values', []):
                logs.append(val[1])
        return {"logs": logs[-100:]}
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Failed to fetch logs: {e}")

@router.get("/{env_id}/health")
def get_health_logs(env_id: str):
    log_file = f"../../logs/{env_id}/health.log"
    if not os.path.exists(log_file):
        raise HTTPException(status_code=404, detail="Health logs not found")
    with open(log_file, "r") as f:
        lines = f.readlines()
    return {"health_logs": lines[-10:]}

@router.post("/{env_id}/outage")
def simulate_outage(env_id: str, req: OutageRequest):
    try:
        result = subprocess.run(
            ["bash", "../simulate_outage.sh", "--env", env_id, "--mode", req.mode],
            capture_output=True, text=True, check=True
        )
        return {"message": "Outage simulated", "output": result.stdout}
    except subprocess.CalledProcessError as e:
        raise HTTPException(status_code=500, detail=f"Simulation failed: {e.stderr}")
