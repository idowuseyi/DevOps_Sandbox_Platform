import os
import time
import json
import urllib.request
from datetime import datetime

print("Health poller started...")
while True:
    if os.path.exists('envs'):
        for filename in os.listdir('envs'):
            if filename.endswith('.json'):
                filepath = os.path.join('envs', filename)
                try:
                    with open(filepath, 'r') as f:
                        state = json.load(f)
                    env_id = state.get('id')
                    if not env_id:
                        continue
                    
                    nginx_port = "80"
                    if os.path.exists(".env"):
                        with open(".env") as envf:
                            for line in envf:
                                if line.startswith("NGINX_PORT="):
                                    nginx_port = line.strip().split("=")[1]
                    req = urllib.request.Request(f"http://localhost:{nginx_port}/health", headers={'Host': f'{env_id}.localhost'})
                    start = time.time()
                    try:
                        res = urllib.request.urlopen(req, timeout=5)
                        status_code = res.getcode()
                        latency = int((time.time() - start) * 1000)
                        failures = 0
                    except urllib.error.HTTPError as e:
                        status_code = e.code
                        latency = int((time.time() - start) * 1000)
                        failures = state.get('consecutive_failures', 0) + 1
                    except urllib.error.URLError as e:
                        status_code = 0
                        latency = int((time.time() - start) * 1000)
                        failures = state.get('consecutive_failures', 0) + 1
                    except Exception:
                        status_code = 500
                        latency = int((time.time() - start) * 1000)
                        failures = state.get('consecutive_failures', 0) + 1
                    
                    # Write to health log
                    os.makedirs(f"logs/{env_id}", exist_ok=True)
                    with open(f"logs/{env_id}/health.log", "a") as hf:
                        hf.write(f"[{datetime.utcnow().isoformat()}] {status_code} - {latency}ms\n")
                    
                    # Update state
                    state['consecutive_failures'] = failures
                    if failures >= 3 and state.get('status') != 'degraded':
                        state['status'] = 'degraded'
                        print(f"[{datetime.utcnow().isoformat()}] WARNING: {env_id} degraded")
                    elif failures == 0 and state.get('status') != 'healthy':
                        state['status'] = 'healthy'
                        print(f"[{datetime.utcnow().isoformat()}] INFO: {env_id} healthy")
                        
                    with open(f"{filepath}.tmp", 'w') as f:
                        json.dump(state, f, indent=2)
                    os.rename(f"{filepath}.tmp", filepath)
                except Exception as e:
                    print(f"Error checking {filename}: {e}")
    time.sleep(30)
