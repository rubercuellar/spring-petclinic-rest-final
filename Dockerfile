FROM eclipse-temurin:21-jre
WORKDIR /app
COPY target/spring-petclinic-rest-*.jar app.jar
USER 10001:10001
EXPOSE 9966
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
