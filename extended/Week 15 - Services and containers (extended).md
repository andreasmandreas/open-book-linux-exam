# Week 15 (extended): Services and containers

A **service** is a program that waits for clients and serves them: web (HTTP), DNS, DHCP, SSH, databases. A **container** packages one application with everything it needs (runtime, libraries, tools) and runs it as an isolated process on the host's kernel. This week connects both: you run services, and increasingly you run them in containers.

Short version: [week-by-week/Week 15](../week-by-week/Week%2015%20-%20Services%20and%20containers.md)

---

## 1. Web servers

### 1.1 What a web server does, step by step

1. **Listens** on an IP and port: 80 (HTTP), 443 (HTTPS). Check with `ss -tlnp | grep -E ':80|:443'`.
2. **Accepts a request** (method, path, headers), e.g. `GET /about.html`.
3. **Maps the URL to something**:
   - a static file: `/about.html` → `DocumentRoot` + path = `/var/www/html/about.html`;
   - a directory listing if there's no index file (often disabled for security);
   - an application (PHP, Python) that builds the page, usually from a database;
   - another server (reverse proxy).
4. **Returns a response**: status code (200 OK, 301 redirect, 403 forbidden, 404 not found, 500 server error), headers, body.
5. **Logs** the request (`/var/log/httpd/access_log`, `error_log`; NGINX `/var/log/nginx/`).

For HTTPS, the server presents a **TLS certificate** and proves it holds the matching **private key**:

| | Certificate | Private key |
| --- | --- | --- |
| Apache (`mod_ssl`) | `SSLCertificateFile` | `SSLCertificateKeyFile` |
| NGINX | `ssl_certificate` | `ssl_certificate_key` |

### 1.2 Apache vs NGINX

| | Apache httpd | NGINX |
| --- | --- | --- |
| Typical role | classic web/app server (LAMP: Linux, Apache, MySQL/MariaDB, PHP) | reverse proxy, load balancer, static files |
| Config on RHEL | `/etc/httpd/conf/httpd.conf`, `/etc/httpd/conf.d/*.conf` | `/etc/nginx/nginx.conf`, `/etc/nginx/conf.d/*.conf` |
| Package / service | `httpd` | `nginx` |
| Syntax check | `apachectl configtest` | `nginx -t` |

### 1.3 Step by step: a working Apache site on RHEL

```bash
sudo dnf install -y httpd
echo 'Hello from RHEL' | sudo tee /var/www/html/index.html
sudo systemctl enable --now httpd
sudo firewall-cmd --permanent --add-service=http
sudo firewall-cmd --reload
curl http://localhost/                    # on the server
curl http://SERVER_IP/                    # from another machine (tests the firewall)
```

Serving from a **non-standard directory or port** needs three more things besides the Apache config (week 10 + 12):

```bash
# content in /srv/web:
sudo semanage fcontext -a -t httpd_sys_content_t '/srv/web(/.*)?'
sudo restorecon -Rv /srv/web
# listening on 30080 (Listen 30080 in httpd.conf):
sudo semanage port -a -t http_port_t -p tcp 30080
sudo firewall-cmd --permanent --add-port=30080/tcp && sudo firewall-cmd --reload
sudo apachectl configtest && sudo systemctl restart httpd
```

If it still fails: `systemctl status httpd`, `journalctl -u httpd`, `tail /var/log/httpd/error_log`, `ausearch -m AVC -ts recent`.

### 1.4 Reverse proxy and load balancing

**Reverse proxy:** the browser talks only to the web server, which forwards some requests to backend apps that aren't directly reachable. Many apps can share one public IP and one TLS certificate.

```nginx
# /etc/nginx/conf.d/site.conf
server {
    listen 80;
    server_name example.com;

    # static files served directly
    root /usr/share/nginx/html;

    # API requests go to an internal app
    location /api/ {
        proxy_pass http://127.0.0.1:8080/;
    }
}
```

Apache equivalent: `ProxyPass "/api/" "http://127.0.0.1:8080/"` (needs `mod_proxy`). On RHEL, a proxying web server also needs the SELinux boolean: `sudo setsebool -P httpd_can_network_connect on`.

**Load balancing:** spread requests over several copies of one app.

```nginx
upstream app_pool {
    server 10.0.0.11:8080;
    server 10.0.0.12:8080;
}
server {
    listen 80;
    location / {
        proxy_pass http://app_pool;
    }
}
```

Apache: `mod_proxy_balancer` with `<Proxy "balancer://pool"> BalancerMember … </Proxy>`. The app instances must then share state (sessions, uploads) through a database or shared storage, because consecutive requests may land on different instances.

### 1.5 Web vulnerabilities

| Vulnerability | What happens | Mitigation |
| --- | --- | --- |
| Path traversal | `download?file=../../etc/app.conf` escapes the public folder | servers/apps that normalize paths; serve only public dirs; SELinux types limit what httpd can read |
| SSRF (server-side request forgery) | a "fetch this URL" feature makes the server call internal services | validate/allow-list outbound URLs; restrict egress |
| Denial of service | a flood of expensive requests exhausts CPU/connections | rate limiting, caching, load balancing, queues |
| Remote code execution | input is evaluated as code | never eval input, least privilege, patch quickly |

---

## 2. Databases

A database keeps data (and its structure) across requests and restarts, and lets many clients read and change it safely at once.

### 2.1 SQL vs NoSQL

| | SQL (relational) | NoSQL |
| --- | --- | --- |
| Model | tables with fixed columns; relations via keys | documents, key-value, wide-column, graph |
| Query | SQL: filter, join, aggregate | engine-specific API/query language |
| Examples | PostgreSQL, MySQL/MariaDB | MongoDB (document), Redis (key-value), Neo4j (graph) |
| Good for | consistent structured data, transactions | flexible structure, caching, huge scale |

**Bookstore example.** PostgreSQL: table `orders` (one row per order) and table `order_items` (one row per book in an order, with `order_id`); a `JOIN` combines them. MongoDB: one `order` document that embeds its list of items; reading an order is one lookup.

### 2.2 CRUD

| Operation | SQL | Example |
| --- | --- | --- |
| Create | `INSERT` | `INSERT INTO books (title, price) VALUES ('Linux', 30);` |
| Read | `SELECT` | `SELECT title FROM books WHERE price < 40;` |
| Update | `UPDATE` | `UPDATE books SET price = 25 WHERE title = 'Linux';` |
| Delete | `DELETE` | `DELETE FROM books WHERE title = 'Linux';` |

`UPDATE`/`DELETE` without `WHERE` change **every** row.

### 2.3 AAA

| | Question | Database example |
| --- | --- | --- |
| Authentication | who are you? | login with user/password or certificate |
| Authorization | what may you do? | `GRANT SELECT ON orders TO reporting;` |
| Accounting | what did you do? | audit log: who changed which rows when |

### 2.4 Database risks

| Risk | Example | Mitigation |
| --- | --- | --- |
| SQL injection | input `' OR 1=1 --` pasted into a query string | **parameterized queries** (input is data, never SQL) |
| Stolen credentials | DB password committed to a Git repo | secret store, rotate the exposed password |
| Excessive privileges | reporting account can `DELETE` | least-privilege `GRANT`s |
| Network exposure | port 5432/3306 open to the internet | firewall to app servers only / private network |
| Exposed backups | public bucket with a dump | encrypt and restrict backups |

---

## 3. Containers vs virtual machines

```
   VM                                       Container
┌───────────┐ ┌───────────┐            ┌─────────┐ ┌─────────┐
│ App       │ │ App       │            │ App     │ │ App     │
│ libs      │ │ libs      │            │ libs    │ │ libs    │
│ guest OS  │ │ guest OS  │            └─────────┘ └─────────┘
│ + kernel  │ │ + kernel  │            container runtime (podman)
└───────────┘ └───────────┘            ────────────────────────
   hypervisor (KVM, VirtualBox)        host OS + ONE shared kernel
   host hardware                       host hardware
```

| | Container | VM |
| --- | --- | --- |
| Isolation by | the host kernel (namespaces, cgroups, SELinux, seccomp) | hypervisor with virtual hardware |
| Kernel | shared with the host | its own guest kernel |
| Start time / size | seconds, MBs | longer, GBs |
| Runs | one main process (or a few) | a whole OS |
| Can run another OS? | no: Linux containers need a Linux kernel and the right CPU architecture | yes |

### 3.1 The kernel features

- **Namespaces = what a process can see.** Each container gets its own view:

  | Namespace | Isolates |
  | --- | --- |
  | PID | process IDs (the app is PID 1 inside) |
  | NET | interfaces, IPs, ports, routes |
  | MNT | mount points / filesystem tree |
  | UTS | hostname |
  | IPC | shared memory, message queues |
  | USER | UID/GID mapping (root inside ≠ root outside) |

  Try it: `sudo unshare --pid --fork --mount-proc bash`, then `ps aux` shows only two processes.

- **cgroups = how much it can use**: CPU, memory, I/O, number of processes; accounting and limits. `podman run --memory 256m --cpus 0.5 …`. systemd uses the same mechanism for services (`systemd-cgls`, `systemd-cgtop`).

### 3.2 Why containers

The same image (code + exact runtime, e.g. Python 3.12 and pinned libraries) runs identically on a laptop, a test server and production: "works on my machine" problems disappear. They're also fast to start, easy to replace and dense (many per host). Limits: the kernel and CPU architecture must be compatible, and external dependencies (a database, secrets, config) still have to be provided.

### 3.3 Tools

| | Docker | Podman (RHEL default) |
| --- | --- | --- |
| Architecture | client + `dockerd` daemon (runs as root by default) | **daemonless**: each container is a child process |
| Rootless | optional mode | default for normal users |
| CLI | `docker …` | same commands: `podman …` (`alias docker=podman` mostly works) |
| Compose | `docker compose` | `podman compose` / `podman-compose` |
| systemd integration | via the daemon | Quadlet / `podman generate systemd` |

Related RHEL tools: **buildah** (build images), **skopeo** (inspect/copy images between registries without pulling).

---

## 4. Images, containers, volumes

```
Containerfile/Dockerfile ──build──▶ image ──run──▶ container (+ writable layer)
                                     ▲  │
                                pull │  │ push
                                  registry (quay.io, registry.access.redhat.com, docker.io)
```

- **Image:** read-only, layered package of the app's files + metadata (default command, exposed ports, user). Named `registry/namespace/name:tag`, e.g. `registry.access.redhat.com/ubi9/httpd-24:latest`.
- **Container:** a running (or stopped) instance of an image with its own config and a thin **writable layer**. One image → many independent containers. Delete the container and its writable layer is gone.
- **Volume / bind mount:** storage outside the container that survives replacement (database files, uploads).
- **Updating:** you don't patch a running container. Build/pull a new image, then replace the container (data lives in the volume).

### 4.1 A Containerfile, explained

```dockerfile
# start from a base image
FROM registry.access.redhat.com/ubi9/python-312

# working directory inside the image
WORKDIR /app

# install dependencies first (cached layer while requirements don't change)
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# then the application code
COPY . .

# documentation: the app listens on 8080
EXPOSE 8080

# run as an unprivileged user
USER 1001

# default command when the container starts
CMD ["python", "app.py"]
```

Each instruction creates a layer. Ordering rarely changing steps first makes rebuilds fast.

```bash
podman build -t myapp:1.0 .
podman images
podman run -d --name myapp -p 8080:8080 myapp:1.0
```

---

## 5. Podman step by step

### 5.1 Basic lifecycle

```bash
sudo dnf install -y container-tools            # podman, buildah, skopeo
podman search httpd                            # search registries
podman pull registry.access.redhat.com/ubi9/httpd-24
podman images                                  # local images

podman run -d --name web -p 8080:8080 registry.access.redhat.com/ubi9/httpd-24
#   -d          detached (background)
#   --name      container name
#   -p H:C      publish host port H → container port C
podman ps                                      # running containers (-a: also stopped)
curl http://localhost:8080/
podman logs web                                # its stdout/stderr (-f to follow)
podman exec -it web /bin/bash                  # shell inside the running container
podman inspect web | less                      # full JSON config (IP, mounts, env…)
podman top web                                 # processes inside

podman stop web; podman start web; podman restart web
podman rm web                                  # remove (stop first, or rm -f)
podman rmi registry.access.redhat.com/ubi9/httpd-24
```

Other useful options:

```bash
podman run -it --rm registry.access.redhat.com/ubi9/ubi bash   # interactive, deleted on exit
podman run -d -e MYSQL_ROOT_PASSWORD=secret --name db …        # -e environment variable
podman run -d --restart=always …                               # restart policy
```

`registries.conf` (`/etc/containers/registries.conf`, per user `~/.config/containers/registries.conf`) lists the registries searched for short names (`unqualified-search-registries`).

### 5.2 Persistent storage, step by step (rootless, with SELinux)

```bash
mkdir -p ~/webdata
echo 'Hello from a volume' > ~/webdata/index.html

podman run -d --name web -p 8080:8080 \
  -v ~/webdata:/var/www/html:Z \
  registry.access.redhat.com/ubi9/httpd-24
curl http://localhost:8080/
```

- `-v HOST_DIR:CONTAINER_DIR` = bind mount.
- **`:Z`** relabels the host directory with a **private** SELinux label (`container_file_t` + this container's MCS categories) so the container may use it. **`:z`** (lowercase) = shared label for several containers. Without it: "Permission denied" inside the container and an AVC denial on the host.
- Rootless file ownership: UID 0 inside maps to **your** UID outside; other container UIDs map to your subordinate range from `/etc/subuid` (`podman unshare ls -ln ~/webdata` shows the ownership as the container sees it; `podman unshare chown 27:27 dir` changes it in that view, useful for images that run as e.g. UID 27 for MySQL).
- Named volumes managed by podman: `podman volume create dbdata`, `-v dbdata:/var/lib/mysql`, `podman volume ls`, `podman volume inspect dbdata`.

### 5.3 Rootless networking and ports

- Rootless containers can't bind host ports below 1024 (e.g. `-p 80:8080` fails as a normal user). Use a high port (8080), run rootful (`sudo podman`), or lower `net.ipv4.ip_unprivileged_port_start`.
- The host firewall still applies: `sudo firewall-cmd --permanent --add-port=8080/tcp && sudo firewall-cmd --reload` for access from other machines.
- Containers on the same user-defined network reach each other **by name**:

  ```bash
  podman network create appnet
  podman run -d --name db --network appnet -e POSTGRES_PASSWORD=pw docker.io/library/postgres:16
  podman run -d --name api --network appnet -p 8000:8000 myapi:1.0
  # inside api, the database is at db:5432; db publishes no host port
  ```

- Inside a container, `localhost` is the container itself, not the host or another container.
- **Pods** group containers sharing one network namespace (they talk via `localhost`): `podman pod create --name app -p 8080:80`, then `podman run --pod app …`.

### 5.4 Compose

`compose.yaml` describes a multi-container app on one host:

```yaml
services:
  web:
    image: docker.io/library/nginx:latest
    ports:
      - "8080:80"
    depends_on:
      - api
  api:
    build: ./api
    environment:
      DATABASE_URL: postgres://app:pw@db:5432/app
  db:
    image: docker.io/library/postgres:16
    environment:
      POSTGRES_USER: app
      POSTGRES_PASSWORD: pw
    volumes:
      - dbdata:/var/lib/postgresql/data

volumes:
  dbdata:
```

`podman compose up -d` (or `docker compose up -d`), `… ps`, `… logs`, `… down` (add `-v` to remove volumes too). Only `web` publishes a port; `db` stays internal.

### 5.5 Running a container as a systemd service

**Rootful** (system service): with Quadlet (RHEL 9.3+), create `/etc/containers/systemd/web.container`:

```ini
[Unit]
Description=Web container

[Container]
Image=registry.access.redhat.com/ubi9/httpd-24
PublishPort=8080:8080
Volume=/srv/web:/var/www/html:Z

[Service]
Restart=always

[Install]
WantedBy=multi-user.target default.target
```

```bash
sudo systemctl daemon-reload            # Quadlet generates web.service
sudo systemctl start web.service
systemctl status web.service
```

(Generated Quadlet units can't be `enable`d; the `[Install]` section makes them start at boot.)

**Rootless** (user service), step by step, e.g. as user `student`:

```bash
# 1. log in directly as the user (ssh student@host), not via "su -": user systemd needs a real session
mkdir -p ~/.config/containers/systemd
vim ~/.config/containers/systemd/web.container      # same as above, but Volume=%h/webdata:/var/www/html:Z (%h = home; ~ is NOT expanded) and WantedBy=default.target
systemctl --user daemon-reload
systemctl --user start web.service
systemctl --user status web.service

# 2. keep user services running after logout and start them at boot:
loginctl enable-linger student          # check: loginctl show-user student | grep Linger
```

**Older method** (deprecated but still in RHEL 9 and many labs): generate a unit from an existing container.

```bash
podman run -d --name web -p 8080:8080 -v ~/webdata:/var/www/html:Z registry.access.redhat.com/ubi9/httpd-24
mkdir -p ~/.config/systemd/user && cd ~/.config/systemd/user
podman generate systemd --name web --files --new     # writes container-web.service
#   --new: the unit creates a fresh container on start and removes it on stop
podman stop web && podman rm web                      # the unit will manage it now
systemctl --user daemon-reload
systemctl --user enable --now container-web.service
loginctl enable-linger
```

Troubleshooting user units: `journalctl --user -u container-web.service`. "Failed to connect to bus" means you're not in a proper login session (used `su`/`sudo -u`): log in via SSH as that user, or use `machinectl shell student@`.

---

## 6. Orchestration

An **orchestrator** manages containers across a **cluster** of hosts: you declare the desired state ("3 replicas of api:2.1"), it places them on nodes, restarts or replaces failed ones, scales them and rolls out new versions gradually.

| Kubernetes object | Meaning |
| --- | --- |
| Pod | smallest unit: one or more containers sharing network/storage |
| Deployment | keeps N replicas of a pod running; rolling updates |
| Service | stable name/IP that load-balances to the pods |
| ConfigMap / Secret | configuration / sensitive values injected into pods |
| PersistentVolume(Claim) | storage that survives pods |

- Kubernetes is powerful but complex to operate; often used as a managed service (EKS, GKE, AKS) or OpenShift (Red Hat's distribution).
- Docker Swarm: simpler services and tasks across Docker hosts.
- `podman generate kube` / `podman kube play` convert between podman containers and Kubernetes YAML.
- Apps must fit the model: stateless services, state in databases/volumes. Over-splitting into many microservices adds network traffic, latency and complexity.

---

## 7. Container security

| Risk | Why | Mitigation |
| --- | --- | --- |
| Container escape | shared kernel: a kernel or runtime bug can break out to the host (VMs have their own kernel + hypervisor boundary) | patch kernel and runtime; SELinux (`container_t` confines containers); seccomp |
| `--privileged` | disables most isolation | avoid; add only the specific capability needed (`--cap-add`) |
| Mounting sensitive host paths | `-v /:/host` or `/etc` writable = host compromise | mount only what's needed, read-only (`:ro`) if possible |
| Docker socket access | `/var/run/docker.sock` = root on the host | don't mount it; rootless podman has no root daemon |
| Root inside the container | if it escapes, it's root | **rootless** podman (user namespaces map container root to your UID) **and** `USER` non-root in the image |
| Untrusted images | malware, outdated packages | trusted registries, signed images, scan images, pin tags/digests |
| Secrets in images | `ENV PASSWORD=…` is readable by anyone with the image | `podman secret`, environment at runtime, secret managers |

---

## 8. Exam-style scenarios

**"Run httpd in a rootless container as user X on port 8080, content from ~/web, started at boot."**

1. `ssh X@host`; `mkdir ~/web && echo hi > ~/web/index.html`
2. Quadlet file `~/.config/containers/systemd/web.container` with `Image`, `PublishPort=8080:8080`, `Volume=%h/web:/var/www/html:Z`, `[Install] WantedBy=default.target` (`%h` = home directory)
3. `systemctl --user daemon-reload && systemctl --user start web`
4. `loginctl enable-linger X` (as X or via sudo)
5. `sudo firewall-cmd --permanent --add-port=8080/tcp && sudo firewall-cmd --reload`
6. Test: `curl localhost:8080`; reboot and test again.

**"Container can't read its mounted directory."** → missing `:Z`/`:z` (SELinux) or ownership inside the user namespace (`podman unshare ls -ln`).

**"`podman run -p 80:80` fails as a normal user."** → privileged port; use 8080 or root.

**"User service stops when the user logs out."** → `loginctl enable-linger`.

---

## 9. Common mistakes

| Mistake | Fix |
| --- | --- |
| data written inside the container lost on `rm` | use a volume/bind mount |
| forgetting `:Z` on RHEL | add `:Z` (or `:z` when shared) |
| `su - user` then `systemctl --user` | log in as the user via SSH |
| no linger | `loginctl enable-linger USER` |
| publishing the database port publicly | keep it on an internal network |
| expecting `localhost` to reach another container | use the container/service name on a shared network |
| editing a generated unit | edit the `.container` file / regenerate |
| firewall not opened for the published port | `firewall-cmd --add-port` |
