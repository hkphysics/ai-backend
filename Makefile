.PHONY: up down logs stratamon

up:
	docker compose up -d

down:
	docker compose down

logs:
	docker compose logs -f

stratamon:
	docker compose exec -it strata strata monitor