# --- Build : compile le jar avec le wrapper Maven ---
FROM eclipse-temurin:17-jdk AS build
WORKDIR /src
COPY mvnw pom.xml ./
COPY .mvn .mvn
RUN ./mvnw -q -B dependency:go-offline
COPY src src
RUN ./mvnw -q -B package -DskipTests && cp target/*.jar app.jar

# --- Runtime : JRE seule, utilisateur non root ---
FROM eclipse-temurin:17-jre
RUN useradd --system --uid 1001 app
WORKDIR /app
COPY --from=build /src/app.jar app.jar
USER 1001
EXPOSE 8083
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
