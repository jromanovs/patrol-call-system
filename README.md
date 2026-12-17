# Patrol Car Call Management System

Web application for the monitoring centre of a private security company: guarded sites, patrol cars, alarm and client calls, dispatching and statistics. What the system does is described in [SPECIFICATION.md](SPECIFICATION.md).

The code is free and open source under the BSD 3-Clause License, see [LICENSE](LICENSE). Third-party components used by the application are covered by their own licences.

## Documents

- [SPECIFICATION.md](SPECIFICATION.md): what the system does.
- [openapi.yaml](openapi.yaml): every address of `/api/v1` in the OpenAPI 3.1 format; the checks hold it to the routes and to the answers (API-12).
- [docs/TERMS.md](docs/TERMS.md): the words of the system and their names in the code.
- [docs/decisions/](docs/decisions/): why the database, sign-in, deploy and external data are what they are, one record per decision.
- [docs/nfr.md](docs/nfr.md): quality requirements with numbers and their checks.
- [docs/operations.md](docs/operations.md): what the server holds, and how its data is restored.
- `.template-version`: the version of the Rails application template this repository was last compared with; the repository is not generated from it, and the differences found are listed in issue #160.

## Requirements

- Ruby, the version in `.ruby-version`
- Node.js 24 with npm
- PostgreSQL
- prettier 3.8.3 (Markdown check)
- Google Chrome (system tests, headless)

## Setup

```sh
bin/setup --skip-server
```

`bin/setup` installs the gems and npm packages, enables the checks before every commit (`.githooks`) and prepares the database.

## First user

There is no self-registration: the administrator creates accounts.

```sh
bin/rails users:create EMAIL=who@example.com NAME="Full Name" ROLE=administrator
```

The password is asked twice without echo. On the server: `bin/kamal app exec --interactive --reuse "bin/rails users:create ..."`.

## A test of the monitoring software

```sh
bin/alarm-sender http://localhost:3000 88-0417
```

`bin/alarm-sender` stands in for the alarm monitoring software (EXT-02, EXT-03). It sends one alarm, an intrusion in zone 1, for the site whose _Number in the monitoring software_ is the second argument, and then the same alarm again; the second sending must give the call of the first and create nothing. A third argument names the number of the alarm; without it one is made of the time. The key of an external system, issued on _External systems_ in the account menu of an administrator, is asked for without echo, or read from the standard input. It ends with 0 when both sendings came as they should, with 1 otherwise, and with 2 when an argument is missing.

```sh
bin/event-receiver 9292 --fail 2
```

`bin/event-receiver` stands in for the software that takes the events of its calls (EVT-01 ... EVT-03). It listens at `http://127.0.0.1:9292/events`, the _Address for events_ of the external system on a local installation, checks the signature of each event with the signing secret it asks for without echo, and says what it received. `--fail N` answers `500` to the first N events, so that the sending again can be seen; `--once` stops after the first event taken, or refused for its signature.

## Errors of production

Every error reported to `Rails.error`, an exception raised in a request or a job among them, is kept in the tables `solid_errors` of the primary database with its class, message, the number of times it happened and the last time. `/errors` lists them to a signed-in administrator; another user is refused, a visitor is sent to the sign-in. An error marked resolved there loses its occurrences older than 30 days. Nothing is sent by e-mail. The log of the container (`bin/kamal app logs`) still holds what never reached Rails.

## Run

```sh
bin/dev
```

## Two installations

The exchange between partners (SPECIFICATION.md 3.12 ... 3.14) is tried on one computer with two installations, each with its own database and port, each the partner of the other. The first answers at `http://127.0.0.1:3000`, the second at `http://localhost:3001`: two host names, so that a browser keeps a sign-in for each. On a local installation the address of a partner may be `http` of this computer.

```sh
npm run build:css
DATABASE_URL=postgres:///patrol_exchange_one bin/rails db:prepare
DATABASE_URL=postgres:///patrol_exchange_two bin/rails db:prepare
DATABASE_URL=postgres:///patrol_exchange_one bin/rails users:create EMAIL=one@example.com NAME="Demo Admin One" ROLE=administrator
DATABASE_URL=postgres:///patrol_exchange_two bin/rails users:create EMAIL=two@example.com NAME="Demo Admin Two" ROLE=administrator
DATABASE_URL=postgres:///patrol_exchange_one bin/rails server -b 127.0.0.1 -p 3000 -P tmp/pids/one.pid
DATABASE_URL=postgres:///patrol_exchange_two bin/rails server -b localhost -p 3001 -P tmp/pids/two.pid
```

Each server runs its jobs in its own process, so a message to the partner leaves as soon as the step is saved. The two share the local secret key base of `tmp/local_secret.txt`; nothing of the exchange depends on it.

Before the scenarios, as an administrator of each:

1. _Partners_, _New partner_: the other installation, its address `http://localhost:3001` on the first and `http://127.0.0.1:3000` on the second. The key and the signing secret shown once go into the form of the partner on the other installation, as _Key from the partner_ and _Signing secret from the partner_.
2. On the second, the partner's tab _We return_: _We take calls from this partner_, and _Call sign of the car_ and _Positions at arrival and at closing_ ticked.
3. On the first: an external system with its key (_External systems_), and a site whose _Number in the monitoring software_ is `88-0417`.
4. On the second: a car with a crew user, and a dispatcher.

Scenario (a), a call-out carried out:

1. `bin/alarm-sender http://127.0.0.1:3000 88-0417` with the key of the external system: the call waits on the board of the first.
2. The dispatcher of the first presses _Hand over to a partner_ and chooses the second: the handover is _offered_; the board of the second shows the call from the first with the number of its site there, with _Accept_ and _Refuse_.
3. The dispatcher of the second dispatches its car: the first shows the handover _accepted_, the step "sent" with the call sign, and its call _dispatched_.
4. The crew of the second accepts and arrives, and the call is closed with an outcome, by the crew or by the dispatcher as the setting of the second says: the first shows each step in the list of steps of its call, the arrival with its distance from the site, the handover _completed_, and offers the partner's outcome to close the call.
5. On each, _Calls_, _Partners_, the other installation chosen, _Compare with the partner_: "All ... call-outs agree".

Scenario (b), a call-out recalled:

1. `bin/alarm-sender http://127.0.0.1:3000 88-0417 A-2`, a call with another number of the alarm.
2. The first hands it over; the second dispatches its car.
3. The dispatcher of the first presses _Withdraw_ with a reason: the handover is _recalled_ on both; the call of the second is cancelled with the reason and its car is free; the call of the first waits for a car again.
4. _Compare with the partner_ on each: the call-outs agree, and the result suggested for this one is _Recalled_.

At the end the servers are stopped with Ctrl+C, and `dropdb patrol_exchange_one patrol_exchange_two` deletes the two databases.

## Checks

```sh
bin/ci
```

Among its steps `bin/schema-check` holds the schema files to their generators: `db/schema.rb` is what the migrations of the branch make of that of `origin/main`, and `db/queue_schema.rb`, `db/cache_schema.rb` and `db/cable_schema.rb` are the files their gems install, of the versions in `Gemfile.lock`. A refused `db/schema.rb` is written again by `bin/rails db:migrate`, never by hand.

On GitHub two workflows run for every pull request and after every push to `main`. `CI` runs `bin/ci`. `Image` builds the image of the application for the server. After a push to `main` the image of the record `main` then points at is kept in the container registry of GitHub under the name of that record; two merges one after the other each get their image. A pull request only shows that the image still builds.

## Dependency updates

Renovate (`renovate.json`) opens one pull request a week, on Monday in Riga time, with every update that is not major, and a pull request of its own for each major update. An update that fixes an advisory reported by the Dependabot alerts of the repository comes at once, outside the schedule. Its Dependency Dashboard issue lists what is pending and the dependencies it found: of npm, those that `package.json` names. A package that is only in `package-lock.json` is not among them, and the advisory of one (`source-map-js`, #186) got no pull request; `bin/ci` fails on it (`npm audit`), and `npm update <package>` takes the fixed version. A major version of Ruby, of `.ruby-version` and of the Dockerfile, comes in one pull request of its own, and so does one of Node.js, of the checks and of the Dockerfile; a minor version of either comes in the weekly group, both of its sources together. No major update of json is offered, since json 3 breaks Rails 8.1, nor of PostgreSQL, whose new major version needs the data upgraded on the server. Renovate does not read `config/importmap.rb`: `bin/importmap outdated` lists the pins that have newer versions, and `bin/ci` fails on a pin with an advisory.

## Deploy

```sh
bin/deploy
```

`bin/deploy` deploys the record `main` points at on GitHub with the image the workflow `Image` built for it. Nothing is built on the deploying machine, which needs no Docker engine. Through the GitHub CLI (`gh`, installed and signed in) it asks GitHub where `main` points and how that build ended, both in the repository the image is named after. It stops before the server is touched, and says why, when the folder holds changes that are in no record, when the folder is not at that record, or when the image is not built yet. Of Kamal's options it takes `--verbose` and `--skip-hooks` and hands them on; any other word stops it, since it could name another record or start a build.

In the container Thruster (`bin/thrust`, the command of the image) starts Puma and takes the requests in front of it: it caches the public assets, compresses the responses and serves the files that Rails sends with X-Sendfile. TLS ends at the proxy of Kamal, so no `TLS_DOMAIN` is set and Thruster speaks plain HTTP.

The server reads the image from the container registry of GitHub with a key that may read packages and nothing else: a personal access token (classic) with the scope `read:packages` alone. The registry accepts only this kind of key, and it reads every package its account may read. Kamal takes it from the macOS keychain (`.kamal/secrets`); the command below asks for it without echo and stores it, or replaces the one already there. A deploy hands the key to the server, which keeps it in the Docker settings of the deploy user. With a key that has expired or is revoked a deploy stops at the sign-in, before the image is pulled, and the site stays as it was.

```sh
security add-generic-password -U -s patrol-call-system -a KAMAL_REGISTRY_PASSWORD -w
```

Production secrets live in `config/credentials/production.yml.enc`; edit them with `bin/rails credentials:edit --environment production`. Kamal reads the key from `config/credentials/production.key` and the database password from the same keychain. None of the three is in the repository, and none is given to the workflows on GitHub.

### Building on the deploying machine

When GitHub cannot build or keep the image, a deploy can build it on the deploying machine, which then needs a running Docker engine. Kamal keeps the image in a registry it runs on that machine and hands it to the server through SSH; no key of a registry is used, though `.kamal/secrets` is still read as a whole. The build reads the images of Docker Hub, the packages of Debian, the gems of rubygems.org and the packages of the npm registry, and nothing from github.com or the container registry of GitHub.

On a branch of its own, never merged, give two settings of `config/deploy.yml` the values below, the registry without a user name and a password, and commit: Kamal builds from the last record.

```yaml
image: patrol_call_system
registry:
  server: localhost:5555
```

```sh
bin/kamal deploy
```

Back on `main`, `bin/deploy` deploys by the usual way again.

`bin/kamal rollback VERSION` starts a version whose container is still on the server from the image it was deployed with; `bin/kamal app containers` lists them, and VERSION is the full name of the record. Run it from a record that has the configuration of that deploy: a version built on the deploying machine and a version built on GitHub have their images under different names.

### Server preparation

The application must see the address of a sender that comes over IPv6. With Docker's defaults it sees an address of the container network instead, and every such sender is logged, and counted by the sign-in limit, as one. Two things on the server prevent that. Docker has to be installed already; `docker version --format '{{.Server.Version}}'` prints its version.

1. Docker adds its IPv6 rules. From Engine 27 on it does, unless `/etc/docker/daemon.json` says `"ip6tables": false`. An older engine needs both keys below in that file, beside any it already has, and a restart of Docker. Without `experimental` such an engine does not start, although `dockerd --validate` accepts the file.

   ```json
   { "experimental": true, "ip6tables": true }
   ```

2. The network Kamal uses has IPv6. On a new server create it before the first `bin/kamal setup --skip-push`, which otherwise creates it without. An engine older than 27 needs the range named: a `/64` of your own under `fd00::/8` (RFC 4193).

   ```sh
   docker network create --ipv6 --subnet fdxx:xxxx:xxxx::/64 kamal
   ```

`.kamal/hooks/pre-deploy` checks both before every deploy and rollback: after the image is pulled, before the network or a container is touched. It reads the network, the engine's version and mode and the settings file on each server through `bin/kamal server exec`, which adds a line to Kamal's audit log there, and stops with the server and the reason. `--skip-hooks` deploys without the check.

An existing network cannot be given IPv6; on a server that already runs it is made again. Do step 1 first. The site is down from the first command below until the deploy ends; the volumes stay. The chain stops at the first command that fails: correct it and run the rest from that command on.

```sh
range=fdxx:xxxx:xxxx::/64
bin/kamal app stop &&
  bin/kamal proxy stop && bin/kamal proxy remove_container &&
  bin/kamal accessory stop db && bin/kamal accessory remove_container db &&
  bin/kamal server exec "docker network rm kamal && docker network create --ipv6 --subnet $range kamal" &&
  bin/kamal accessory boot db &&
  bin/deploy
```
