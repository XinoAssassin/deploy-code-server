.PHONY: init build up down restart logs pull config

init:
	@test -f .env || cp .env.example .env
	@echo "已创建 .env，请先修改其中的 PASSWORD。"

build:
	docker compose build --pull

up:
	docker compose up -d --build

down:
	docker compose down

restart:
	docker compose restart

logs:
	docker compose logs -f --tail=200

pull:
	docker compose pull

config:
	docker compose config
