# ---------------------------------------------------------------------------
# Stage 1 - Build
# ---------------------------------------------------------------------------
FROM maven:3.9-eclipse-temurin-17 AS build

WORKDIR /workspace

COPY pom.xml .
RUN mvn dependency:go-offline -B

COPY src ./src
RUN mvn package -DskipTests -B

# ---------------------------------------------------------------------------
# Stage 2 - Runtime
# ---------------------------------------------------------------------------
FROM eclipse-temurin:17-jre-alpine

RUN addgroup -S app && adduser -S app -G app

WORKDIR /app

COPY --from=build /workspace/target/*.jar app.jar

RUN chown -R app:app /app
USER app

ENV JAVA_OPTS="-XX:MaxRAMPercentage=75.0 -XX:+UseG1GC"

EXPOSE 18080

ENTRYPOINT ["sh", "-c", "java ${JAVA_OPTS} -jar app.jar"]
