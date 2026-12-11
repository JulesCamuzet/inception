include srcs/.env

LOGIN   := $(strip $(LOGIN))
COMPOSE = docker compose -f srcs/docker-compose.yml
DATA    = /home/$(LOGIN)/data

all: up

check:
	@test -n "$(LOGIN)" || { echo "LOGIN vide dans srcs/.env"; exit 1; }

up: check
	mkdir -p "$(DATA)/mariadb" "$(DATA)/wordpress"
	$(COMPOSE) up -d --build

down:
	$(COMPOSE) down

stop:
	$(COMPOSE) stop

start:
	$(COMPOSE) start

logs:
	$(COMPOSE) logs -f

ps:
	$(COMPOSE) ps

clean: down
	docker system prune -af

fclean: check
	$(COMPOSE) down -v --rmi all
	sudo rm -rf "$(DATA)/mariadb" "$(DATA)/wordpress"
	docker system prune -af

re: fclean all

.PHONY: all check up down stop start logs ps clean fclean re
