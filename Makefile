.PHONY: up down logs stratamon build.% logs.% up.% down.% restart.% restart reboot.% reboot prune images-on images-off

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

# Image-generation toggle. ComfyUI runs only under the "images" compose
# profile; with it off the RTX 3060 gives its full VRAM to inference.
# images-on also activates the llama-swap "images-on" profile, which pins
# interactive-coding to the VRAM-reserved Magnitude peer.
images-on:
	@docker compose --profile images up -d comfyui && \
	docker compose exec -T llama-swap sh -c \
		'curl -sf -X PUT http://localhost:8080/api/profiles/active \
		 -H "Authorization: Bearer $$INTERNAL_API_KEY" \
		 -d "{\"name\":\"images-on\"}"'

images-off:
	@docker compose --profile images stop comfyui && \
	docker compose exec -T llama-swap sh -c \
		'curl -sf -X PUT http://localhost:8080/api/profiles/active \
		 -H "Authorization: Bearer $$INTERNAL_API_KEY" \
		 -d "{\"name\":null}"'
