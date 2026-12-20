.PHONY: up down logs stratamon build.% logs.% up.% down.% restart.%

up:
	docker compose up -d

down:
	docker compose down

logs:
	docker compose logs -f

stratamon:
	docker compose exec -it strata strata monitor

build:
	docker compose build

pull:
	docker compose pull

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

pull.%:
	docker compose pull $*
