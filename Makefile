include .env
export

.PHONY: up down create destroy logs health simulate clean

up:
	@echo "Starting DevOps Sandbox Platform..."
	@mkdir -p envs logs/archived nginx/conf.d
	@touch logs/cleanup.log
	@docker compose up -d
	@echo "Starting Cleanup Daemon..."
	@nohup bash platform/cleanup_daemon.sh > logs/cleanup_daemon_out.log 2>&1 & echo $$! > logs/cleanup_daemon.pid
	@echo "Starting Health Poller..."
	@nohup python3 monitor/health_poller.py > logs/health_poller_out.log 2>&1 & echo $$! > logs/health_poller.pid
	@echo "Starting Control API..."
	@cd platform/api && nohup uvicorn main:app --host 0.0.0.0 --port $(API_PORT) > ../../logs/api_out.log 2>&1 & echo $$! > logs/api.pid
	@echo "Platform is UP."

down:
	@echo "Stopping Control API, Health Poller, and Cleanup Daemon..."
	@-kill `cat logs/api.pid` 2>/dev/null || true
	@-kill `cat logs/health_poller.pid` 2>/dev/null || true
	@-kill `cat logs/cleanup_daemon.pid` 2>/dev/null || true
	@rm -f logs/*.pid
	@echo "Destroying all active environments..."
	@for f in envs/*.json; do \
		if [ -f "$$f" ]; then \
			env_id=$$(basename "$$f" .json); \
			bash platform/destroy_env.sh "$$env_id"; \
		fi \
	done
	@echo "Stopping core infrastructure..."
	@docker compose down
	@echo "Platform is DOWN."

create:
	@read -p "Enter environment name: " NAME; \
	read -p "Enter TTL (seconds) [$(DEFAULT_TTL)]: " TTL; \
	TTL=$${TTL:-$(DEFAULT_TTL)}; \
	bash platform/create_env.sh "$$NAME" "$$TTL"

destroy:
	@if [ -z "$(ENV)" ]; then echo "Usage: make destroy ENV=<env-id>"; exit 1; fi
	@bash platform/destroy_env.sh "$(ENV)"

logs:
	@if [ -z "$(ENV)" ]; then echo "Usage: make logs ENV=<env-id>"; exit 1; fi
	@curl -s -G "http://localhost:$(LOKI_PORT)/loki/api/v1/query_range" --data-urlencode 'query={env="$(ENV)"}' | jq -r '.data.result[]?.values[]? | .[1]' 

health:
	@echo "Environment Health Status:"
	@echo "--------------------------"
	@for f in envs/*.json; do \
		if [ -f "$$f" ]; then \
			jq -r '"\(.id) - \(.name): \(.status)"' "$$f"; \
		fi \
	done

simulate:
	@if [ -z "$(ENV)" ] || [ -z "$(MODE)" ]; then echo "Usage: make simulate ENV=<env-id> MODE=<crash|pause|network|recover>"; exit 1; fi
	@bash platform/simulate_outage.sh --env "$(ENV)" --mode "$(MODE)"

clean: down
	@echo "Cleaning up state and logs..."
	@rm -rf envs/*
	@rm -rf logs/*
	@rm -rf nginx/conf.d/*
	@echo "Clean complete."
