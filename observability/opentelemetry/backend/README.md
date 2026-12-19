# Backend instrumentation

OneSub's backend is a Java 21 Spring Boot executable JAR running as a systemd
service on the Azure backend VM scale set. Use the OpenTelemetry Java agent to
capture common Spring MVC, HTTP client, JDBC, and JVM telemetry without adding
vendor-specific instrumentation to application code.

The configured OTLP endpoint is in [`otel.env.example`](./otel.env.example).
The Dynatrace authorization header must be created at runtime from a secret
read from Key Vault; never put the token in this example file.

## Deployment checklist

- The backend refresh script installs the pinned Java agent and verifies its
  SHA-256 checksum before activating it.
- The VMSS uses manual upgrades. Apply the updated model and explicitly
  upgrade/replace existing instances so they receive the updated refresh script.
- Add `-javaagent:/opt/otel/opentelemetry-javaagent.jar` to the JVM options
  while preserving OneSub's existing heap and metaspace settings.
- The refresh script reads the token from Key Vault and writes the header only
  to the protected backend runtime environment file.
- Keep authorization headers, cookies, request bodies, and personal data out
  of telemetry.
- Check that telemetry export failures do not make the application
  unresponsive or fail its health checks.

Do not install the example environment file directly as a systemd
`EnvironmentFile`; it contains placeholders and omits the secret header.
