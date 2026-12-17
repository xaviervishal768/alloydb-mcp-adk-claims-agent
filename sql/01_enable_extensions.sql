-- Task 1: Enable pgvector extension and grant embedding execution permissions.
-- Prerequisite: google_ml_integration extension is enabled on the AlloyDB cluster,
-- and the AlloyDB service account has roles/aiplatform.user (Vertex AI / Agent Platform User).

CREATE EXTENSION IF NOT EXISTS vector;

GRANT EXECUTE ON FUNCTION embedding TO postgres;
