*This project has been created as part of the 42 curriculum by jcamuzet.*

# Inception

## Description

Inception is a system administration project. The goal is to build a small web
infrastructure with **Docker Compose**, inside a virtual machine. Every image is
built from our own Dockerfiles; no ready-made service image is pulled.

The stack serves a **WordPress** website over HTTPS at `https://jcamuzet.42.fr`.
It has three services, each in its own container:

| Service     | Role                                                                 | Port (internal) |
|-------------|----------------------------------------------------------------------|-----------------|
| `nginx`     | The only entry point. HTTPS reverse proxy, TLSv1.2/TLSv1.3 only        | 443 (published) |
| `wordpress` | WordPress + PHP-FPM, without nginx. Installed and configured with wp-cli | 9000           |
| `mariadb`   | The WordPress database, without nginx                                  | 3306            |

```
            Host / VM (only port 443 open)
                         │
                   ┌─────▼─────┐
                   │   nginx   │ TLS 1.2 / 1.3
                   └─────┬─────┘
          ── docker network "inception" (bridge) ──
                         │ FastCGI :9000
                   ┌─────▼─────┐        ┌───────────┐
                   │ wordpress │──3306──▶  mariadb  │
                   └─────┬─────┘        └─────┬─────┘
                         │                    │
          volume "wordpress"            volume "mariadb"
   /home/jcamuzet/data/wordpress   /home/jcamuzet/data/mariadb
```

## Instructions

### Prerequisites
- A Debian virtual machine with **Docker Engine** and the **Docker Compose v2** plugin.
- `make` and `sudo`. Your user must be in the `docker` group.
- The domain must resolve to the machine:
  ```bash
  echo "127.0.0.1 jcamuzet.42.fr" | sudo tee -a /etc/hosts
  ```

### Configuration
1. `srcs/.env` holds the non-sensitive settings: login, domain, database name and
   WordPress user names and e-mails. It contains **no password**.
2. Create the `secrets/` folder at the repository root. It is git-ignored, so you
   need to create it after cloning:
   ```bash
   mkdir -p secrets
   echo "<db_password>"      > secrets/db_password.txt
   echo "<db_root_password>" > secrets/db_root_password.txt
   printf 'WP_ADMIN_PASSWORD=<admin_password>\nWP_USER_PASSWORD=<user_password>\n' > secrets/credentials.txt
   chmod 600 secrets/*
   ```
   Do not use spaces, quotes or `$` in the passwords: `credentials.txt` is sourced by a shell script.

### Run
| Command      | Effect                                                                 |
|--------------|------------------------------------------------------------------------|
| `make`       | Creates the data folders, builds the images and starts the stack        |
| `make down`  | Stops and removes the containers. Data is kept                         |
| `make stop` / `make start` | Pauses or resumes the containers                         |
| `make ps` / `make logs`    | Shows the container status or follows the logs           |
| `make clean` | `down` + removes unused images                                          |
| `make fclean`| Removes the containers, images, volumes **and data** in `/home/jcamuzet/data` |
| `make re`    | `fclean` + `make`                                                       |

Then open **https://jcamuzet.42.fr**. The browser shows a warning because the
certificate is self-signed. The admin panel is at `/wp-admin`.

More details: [USER_DOC.md](USER_DOC.md) (using the stack) and
[DEV_DOC.md](DEV_DOC.md) (developer setup).

## Project description

### Use of Docker and sources included
```
Makefile                      builds and runs everything through docker compose
secrets/                      passwords (git-ignored), mounted as Docker secrets
srcs/.env                     non-sensitive variables
srcs/docker-compose.yml       services, network, named volumes, secrets
srcs/requirements/<service>/
    Dockerfile                image definition, one per service
    conf/                     configuration files copied into the image
    tools/                    entrypoint scripts
```

### Main design choices
- **Base image: `debian:bookworm`.** Debian 12 is the penultimate stable release,
  as the subject requires. All images use an explicit tag and never `latest`. Our
  own images are tagged `<service>:inception`.
- **One process per container, running as PID 1.** Each entrypoint ends with
  `exec`, so the daemon replaces the shell and receives signals directly
  (`docker stop` sends SIGTERM to it): `exec mariadbd`, `exec php-fpm8.2 -F`,
  `nginx -g "daemon off;"`. There is no `tail -f`, `sleep infinity` or infinite loop.
- **Initialization runs only on the first start.** MariaDB is configured with
  `mariadbd --bootstrap`, which runs the SQL without starting a network server.
  WordPress is installed with **wp-cli** only if `wp-config.php` does not exist yet.
  On later starts, the data already in the volumes is reused.
- **Readiness.** `depends_on` only sets the start order. The WordPress script
  therefore waits for MariaDB with `mariadb-admin ping`, limited to 30 tries.
- **TLS.** A self-signed certificate is generated at build time with OpenSSL.
  nginx only accepts `TLSv1.2` and `TLSv1.3`. Port 80 is never opened.
- **Service discovery.** Containers reach each other by service name
  (`mariadb:3306`, `wordpress:9000`) through the DNS of the bridge network.
- **Restart policy.** `restart: always` brings a container back after a crash.
- **WordPress users.** There is one administrator, whose name does not contain "admin",
  and one author.

### Virtual Machines vs Docker
A **virtual machine** emulates a whole computer and runs its own kernel on top of
a hypervisor. It gives strong isolation, but it is heavy: it boots in minutes, uses
gigabytes of disk and reserves its memory.
A **Docker container** is an isolated process that shares the host kernel. Isolation
comes from namespaces and resources are limited by cgroups. It starts in seconds,
its images are small and made of reusable layers, and the Dockerfile describes the
environment so it can be rebuilt the same way every time. Its isolation is weaker
than a VM's because the kernel is shared.
In this project, both are used together: the VM provides an isolated host, and
Docker runs and isolates each service inside it.

### Secrets vs Environment Variables
**Environment variables** are simple to use for configuration (domain, database
name, user names). However, they are visible in `docker inspect`, they are
inherited by child processes and they often end up in logs or in Git.
**Docker secrets** are files mounted read-only into `/run/secrets/<name>`, and only
in the containers that declare them. They do not appear in `docker inspect` or in the
image layers, and here they are kept out of Git.
In this project, `.env` only holds non-sensitive settings, and every password
(database, root, WordPress users) is a secret that the entrypoint scripts read at runtime.

### Docker Network vs Host Network
With the **host network**, a container shares the host's network stack. There is
no isolation: every port the service opens is exposed on the host, and port
conflicts are possible.
A **user-defined bridge network** (here `inception`) gives the containers a private
network with built-in DNS, so they can use each other's service names. Nothing is
reachable from outside unless it is published. Here, only nginx publishes a port
(`443:443`). MariaDB and PHP-FPM can only be reached from inside the network.
`network: host` and `links` are not used.

### Docker Volumes vs Bind Mounts
A **bind mount** maps any host path into a container. It depends on the host's
directory layout and permissions, and Docker does not manage it.
A **named volume** is managed by Docker: you can list it, inspect it and remove it
with `docker volume` commands, and it is independent of the host's layout.
This project uses two **named volumes**, `mariadb` and `wordpress`. The subject requires
the data to live in `/home/jcamuzet/data`, so the `local` driver is configured with
`driver_opts` (`type: none`, `o: bind`, `device: /home/jcamuzet/data/...`). The
data is stored at that path, while the volumes are still named volumes managed by
Docker. The services refer to them by name (`mariadb:/var/lib/mysql`), not by a
host path.

## Resources

### Documentation
- Docker docs: [Dockerfile reference](https://docs.docker.com/reference/dockerfile/),
  [Compose file reference](https://docs.docker.com/reference/compose-file/),
  [Volumes](https://docs.docker.com/engine/storage/volumes/),
  [Networking](https://docs.docker.com/engine/network/),
  [Secrets in Compose](https://docs.docker.com/compose/how-tos/use-secrets/)
- [Dockerfile best practices](https://docs.docker.com/build/building/best-practices/)
- [NGINX: configuring HTTPS servers](https://nginx.org/en/docs/http/configuring_https_servers.html)
  and [ngx_http_fastcgi_module](https://nginx.org/en/docs/http/ngx_http_fastcgi_module.html)
- [PHP-FPM configuration](https://www.php.net/manual/en/install.fpm.configuration.php)
- [MariaDB documentation](https://mariadb.com/kb/en/documentation/)
- [WP-CLI commands](https://developer.wordpress.org/cli/commands/)
- Background on PID 1 in containers: why `exec` matters and how signals reach the process

### Use of AI
An AI assistant (Claude) was used as a learning and productivity aid:
- **Planning:** splitting the subject into ordered steps, from setting up the VM to evaluation checks.
- **Debugging:** for example, the missing `php8.2-zip` extension (wp-cli needs
  `ZipArchive`), the VirtualBox port forwarding, and hardening the `fclean` rule
  of the Makefile.
- **Documentation:** a first draft of this README.

Every file was reviewed, tested in the VM and adjusted by me. I can explain each
line during the evaluation.
