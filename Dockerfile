FROM eclipse-temurin:17-jdk-jammy AS build

WORKDIR /app
COPY pom.xml .
COPY src ./src

RUN apt-get update && apt-get install -y maven && rm -rf /var/lib/apt/lists/*
RUN mvn clean package -q -DskipTests

FROM eclipse-temurin:17-jre-jammy

WORKDIR /app
COPY --from=build /app/target/cucina-1.0-SNAPSHOT.jar cucina.jar
COPY config-docker.yml config.yml

EXPOSE 8080 8081

ENTRYPOINT ["java", "-jar", "cucina.jar", "server", "config.yml"]
