.PHONY: up down logs stratamon build.% logs.% up.% down.% restart.% restart reboot.% reboot prune

up:
	docker compose up -d

down:
	docker compose down

logs:
	docker compose logs -f

restart:
	docker compose restart

reboot:
	docker compose down
	docker compose up -d

stratamon:
	docker compose exec -it strata strata monitor

build:
	docker compose build

pull:
	docker compose pull

prune:
	docker system prune -f
	docker buildx prune -f

build.%:
	docker compose build $*

logs.%:
	docker compose logs -f $*

up.%:
	docker compose up -d $*

down.%:
	docker compose stop $*

restart.%:
	docker compose restart $*

reboot.%:
	docker compose stop $*
	docker compose up -d $*

pull.%:
	docker compose pull $*
