# Render (or any Docker host) builds the backend from this file. Root directory: vms-backend
# Base images are pinned by digest so every build uses the same bytes; Dependabot (docker) proposes updates.
# Build stage: compile with the Maven wrapper. Tests run in CI (.github/workflows/ci.yml), not on every deploy.
FROM eclipse-temurin:25-jdk@sha256:ce2ef9d2d67a68de5e196d4de9d743327c44a10b57fe02ec39f572c652cacfd3 AS build
WORKDIR /app
COPY .mvn/ .mvn/
COPY mvnw pom.xml ./
RUN sh mvnw -B -ntp dependency:go-offline
COPY src/ src/
RUN sh mvnw -B -ntp -DskipTests package

# Run stage: JRE only, no source code or build tools.
FROM eclipse-temurin:25-jre@sha256:4ed132f6832e9804b123e89a849a7b4502756ae64a4ee08ebab939d9d5d0a9fa
WORKDIR /app
COPY --from=build /app/target/app.jar app.jar
# Small instances (e.g. Render free, 512 MB): size the heap from the container limit.
ENV JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=75"
# One JSON object per log line (includes the requestId), so logs can be searched and shipped. Local runs keep plain text.
ENV LOGGING_STRUCTURED_FORMAT_CONSOLE=ecs
# Render sets PORT; application.properties reads it (default 9001).
EXPOSE 9001
# Non-root user without a shell login; the app only needs to read app.jar.
USER 1000:1000
ENTRYPOINT ["java", "-jar", "app.jar"]
