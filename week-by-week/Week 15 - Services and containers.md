# Week 15 — Services and containers

A service serves something to clients (web, DNS, DHCP, SSH, databases); containers package an application with its dependencies and isolate it using kernel namespaces and cgroups, sharing the host kernel.

## Web servers (Apache httpd, NGINX)

- Apache: classic LAMP stack (Linux, Apache, MySQL, PHP) server. NGINX: newer, very common as reverse proxy and load balancer.
- What they do:
  - Accept HTTP requests on an IP and port (80 HTTP, 443 HTTPS) and return responses.
  - Serve static files (URL → file, e.g. `/about.html` → `/var/www/site/about.html`) and directory listings when there is no index file.
  - Run server-side code: hand the request to an application (PHP, Python) that builds the page from a database.
  - Present TLS certificates and prove possession of the private key (NGINX `ssl_certificate`/`ssl_certificate_key`; Apache `SSLCertificateFile`/`SSLCertificateKeyFile`).
  - Reverse proxy: browser → web server → backend; e.g. static pages served directly and `/api/` forwarded to an internal app (NGINX `proxy_pass`, Apache `ProxyPass`). Lets many apps share one public IP.
  - Load balancing: spread requests across several instances of the same app (NGINX `upstream`, Apache `mod_proxy_balancer` + `BalancerMember`); apps must handle shared state and database access.

| Vulnerability | Example | Mitigation |
| --- | --- | --- |
| Path traversal | `../` in a download feature exposes a config file | traversal-safe server, serve only public files, SELinux types |
| SSRF | link-preview feature makes the server call a private internal service | validate and restrict outbound requests |
| Denial of service | flood of expensive report requests exhausts capacity | rate limiting, load balancing, queues |
| Remote code execution | app evaluates untrusted input as code | never eval input, least privilege, patching |

## Databases

- Keep data (with its description/schema) available across requests and restarts.

|  | SQL | NoSQL |
| --- | --- | --- |
| Data model | tables with fixed columns, relations | documents, key-value, graphs |
| Queries | SQL: filter, join, aggregate | depends on engine and model |
| Examples | MySQL, PostgreSQL | MongoDB (documents), Redis (key-value), Neo4j (graph) |

Bookstore example: in PostgreSQL an order and its line items sit in separate tables joined by order ID; in MongoDB the whole order is one document with embedded items, read in one go.

- CRUD: Create = `INSERT`, Read = `SELECT`, Update = `UPDATE`, Delete = `DELETE`.
- AAA: Authentication (verify the login/role), Authorization (`GRANT SELECT ON orders TO reporting`), Accounting (audit logging of who changed what).

| Risk | Example | Mitigation |
| --- | --- | --- |
| SQL injection | search box text pasted into SQL changes the query | parameterized queries |
| Stolen credentials | password committed to a shared repo | secret storage, rotate exposed passwords |
| Excessive privileges | reporting account can delete orders | least privilege grants |
| Network exposure | DB port reachable from the internet | firewall to approved hosts/private network |
| Exposed backups | public backup with customer data | encrypt backups, restrict access |

## Containers vs VMs

|  | Linux container | Virtual machine |
| --- | --- | --- |
| Isolation | kernel isolates processes | hypervisor provides virtual hardware |
| Kernel | shares the host kernel | each VM boots its own guest kernel |
| Runs | one main process (or a few) | full guest OS + apps |

- Namespaces = what a process can see (separate PID, network, mount, user, hostname views). cgroups = how much it can use (CPU, memory accounting and limits).
- Why: reproducible environment (code + runtime + libraries + tools, e.g. Python 3.12 + exact libs) runs the same on a laptop and a server. Still needs a compatible kernel and CPU architecture; external services (DB) are configured separately.
- Tools: Docker (first popular; daemon runs as root by default, rootless mode exists), Podman (RHEL default, daemonless, rootless by default).

## Images, containers, volumes

- Dockerfile → build image → create/start container. An image is a read-only package of app files + start instructions (built locally or pulled from a registry). A container is a running instance with its own config and a writable layer; one image can start many independent containers.
- Data that must survive container replacement (e.g. PostgreSQL data) goes in a volume.
- Containers are not updated in place: build a new image and replace the container.

## Networking and Compose

- Containers on the same Compose network reach each other by service name (API connects to `db:5432`). Each container's `localhost` is itself.
- Publishing a port maps host port → container port (publish NGINX's 80/443, keep PostgreSQL unpublished and internal).
- `compose.yaml` describes services (images or build instructions), networks, volumes and published ports; `docker compose up` starts them together on one host (e.g. `web`, `api`, `db`).

## Orchestration

- An orchestrator places workloads on cluster nodes and keeps them matching the declared config: replaces failed instances, scales, rolls out versions.
- Kubernetes: Pods; a Deployment keeps N replicas; a Service gives a stable endpoint. Powerful but complex to run (often bought as a managed service). Docker Swarm: simpler, services and tasks across Docker hosts.
- Apps must be designed for it (stateless services, microservices), and over-splitting adds network traffic and complexity.

## Container security

- Container escape: a kernel or runtime flaw can break out to the host because the kernel is shared; VMs have a separate kernel and hypervisor boundary.
- Excessive privileges weaken isolation: `--privileged` containers, writable mounts of sensitive host paths, access to the rootful Docker socket.
- Rootless mode: root inside the container maps to an unprivileged UID on the host (user namespaces). Separately, run the app as a non-root user inside the image (`USER` in the Dockerfile).
