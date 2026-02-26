# Cucina

A Dropwizard service with application-level MariaDB sharding via [dropwizard-db-sharding-bundle](https://github.com/santanusinha/dropwizard-db-sharding-bundle).

## Prerequisites

- Java 17+
- Maven 3.9+
- Docker & Docker Compose

## Quick Start

### 1. Start MariaDB

```bash
docker compose up -d
```

This starts a MariaDB 11 instance on port 3306 and creates two shard databases: `cucina_shard0` and `cucina_shard1`.

### 2. Build

```bash
mvn clean install
```

### 3. Run

```bash
java -jar target/cucina-1.0-SNAPSHOT.jar server config.yml
```

The app starts on port **8080** (API) and **8081** (admin).

## API

### Create an Order

```bash
curl -X POST http://localhost:8080/orders \
  -H 'Content-Type: application/json' \
  -d '{
    "orderId": "ORD-001",
    "customerName": "Alice",
    "item": "Margherita Pizza",
    "quantity": 2
  }'
```

### Get an Order

```bash
curl http://localhost:8080/orders/ORD-001
```

## Health Check

```
http://localhost:8081/healthcheck
```

## Cleanup

```bash
docker compose down -v
```
