# Frontend monitoring

The React application is built as static assets and served by Nginx. Use the
Dynatrace trial's generated Real User Monitoring (RUM) JavaScript snippet for
browser page-load, user-action, and JavaScript-error visibility.

Add the generated snippet to the frontend HTML entry point only after reviewing
the environment-specific settings. The entry point is
[`index.html`](../../../onesub-frontend/index.html). The snippet may contain a
public application identifier, but must never contain a Dynatrace ingest
platform token.

After enabling RUM, verify the browser-to-backend trace-context linking in
Dynatrace. Keep the API same-origin through Nginx where possible; review
allowed origins and trace-context propagation if the frontend or API hostnames
are separated.

OpenTelemetry browser RUM capabilities are not yet as complete as dedicated
RUM products. See
[Dynatrace's OpenTelemetry overview](https://docs.dynatrace.com/latest/ingest/opentelemetry)
for its current frontend guidance.
