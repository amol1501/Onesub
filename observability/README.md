# OneSub observability

This directory is the home for OneSub observability configuration and
implementation notes.

## OpenTelemetry

The initial integration targets the Spring Boot backend running on the Azure
backend VM scale set. It uses the OpenTelemetry Java agent and exports OTLP
over HTTP/protobuf to Dynatrace. Frontend browser monitoring is documented
separately and can be added after backend traces are verified.

```text
observability/
├── README.md
└── opentelemetry/
    ├── README.md
    ├── backend/
    │   ├── README.md
    │   └── otel.env.example
    └── frontend/
        └── README.md
```

The backend agent, Dynatrace export settings, and Key Vault token retrieval are
implemented in the infrastructure refresh flow. They become active only after
the changes are committed, deployed through Jenkins, and the backend VMSS
instances receive the updated model. Frontend RUM remains documented guidance.
