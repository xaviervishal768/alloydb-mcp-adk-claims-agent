# AlloyDB + MCP Toolbox + Google ADK Claims Agent

A three-tier enterprise AI agent architecture on Google Cloud that enables Cymbal Insurance adjusters to query structured insurance policies and unstructured repair/claims knowledge base articles using natural language—**without giving the AI agent direct database access**.

## Architecture

Instead of letting an LLM agent hold database credentials or execute arbitrary SQL against production data, database interactions are isolated behind **MCP Toolbox for Databases** running on Cloud Run with least-privilege IAM and Secret Manager-backed configuration.

![Three-Tier Secure AI Agent Architecture on Google Cloud](docs/architecture_diagram.jpg)

> **40-Second Architecture & Live Demo Walkthrough:** Watch or download [`docs/alloydb_mcp_adk_explainer.mp4`](docs/alloydb_mcp_adk_explainer.mp4).

```mermaid
flowchart LR
    User["Insurance Adjuster (ADK CLI)"] --> Agent["Google ADK Agent<br/>(claims_assistant · Gemini 3.8 Flash)"]
    Agent -- "Vertex AI Global Endpoint" --> Gemini["Vertex AI<br/>(Gemini 3.8 Flash)"]
    Agent -- "HTTPS Tool Calls<br/>(ToolboxSyncClient)" --> CloudRun["Cloud Run Service<br/>(MCP Toolbox for Databases)"]
    CloudRun -- "Mounted Secret<br/>(/app/tools.yaml)" --> Secrets["Secret Manager"]
    CloudRun -- "Serverless VPC Connector<br/>(alloydb-connector)" --> AlloyDB["AlloyDB for PostgreSQL<br/>(pgvector + google_ml_integration)"]
    AlloyDB -- "In-DB Embeddings<br/>(text-embedding-005)" --> Embeddings["Vertex AI Embeddings"]
```

### Three-Tier Separation of Concerns

| Tier | Technology | Responsibility |
| --- | --- | --- |
| **Data Layer** | AlloyDB for PostgreSQL (`pgvector`, `google_ml_integration`) | Stores 50 structured & unstructured insurance records (25 policies + 25 KB articles), generates 768-dim `text-embedding-005` vectors in-database, and serves indexed similarity search. |
| **Secure API Layer** | MCP Toolbox for Databases on Cloud Run + Secret Manager + VPC Connector | Exposes only approved, parameterized SQL tools (`find_similar_customer_records`, `get_record_by_id`) using a dedicated `toolbox-identity` service account. |
| **Agent Layer** | Google Agent Development Kit (ADK) + Gemini 3.8 Flash | Loads the `customer_data_tools` toolset over HTTPS and routes adjuster questions between semantic vector search and exact policy/article lookups. |

---

## Repository Structure

```text
alloydb-mcp-adk-claims-agent/
├── docs/
│   ├── architecture_diagram.jpg       # 16:9 three-tier architecture visual
│   └── alloydb_mcp_adk_explainer.mp4  # 40s animated architecture & live CLI explainer video
├── sql/
│   ├── 01_enable_extensions.sql       # Enable pgvector and grant embedding() execution
│   ├── 02_create_table.sql            # Create customer_records_data with vector(768) column
│   ├── 03_seed_data.sql               # Seed 50 fictional Cymbal Insurance policies & KB articles
│   ├── 04_generate_embeddings.sql     # Generate text-embedding-005 vectors inside AlloyDB
│   ├── 05_vector_search_examples.sql  # Cosine similarity (<=>) vector search query example
│   └── 06_create_vector_index.sql     # Create vector index on abstract_embeddings
├── toolbox/
│   └── tools.yaml                     # Parameterized MCP Toolbox config (sanitized placeholders)
├── scripts/
│   ├── setup_iam_and_secrets.sh       # Provision IAM roles & alloydb-password secret
│   ├── deploy_toolbox.sh              # Render tools.yaml into Secret Manager & deploy Cloud Run
│   └── run_toolbox_local.sh           # Optional local runner for MCP Toolbox binary
├── agent/
│   └── multi_tool_agent/
│       ├── __init__.py                # ADK package entry point
│       ├── agent.py                   # ADK claims_assistant root_agent definition
│       └── .env.example               # Template for Vertex AI & SECURE_API_URL config
├── requirements.txt
└── README.md
```

---

## Exposed MCP Tools (`customer_data_tools`)

Defined in [`toolbox/tools.yaml`](toolbox/tools.yaml):

1. **`find_similar_customer_records(query_text, limit)`** — Performs semantic similarity search against `customer_records_data.abstract_embeddings` using real-time `embedding('text-embedding-005', $1)::vector <=> abstract_embeddings`.
2. **`get_record_by_id(record_id)`** — Performs an exact parameterized lookup by policy or article ID (e.g., `POL-11000139`, `ART-10326507`).

---

## Setup & Deployment

### Prerequisites

- Google Cloud project with **AlloyDB for PostgreSQL** (`cymbal-cluster` / `cymbal-instance`, `google_ml_integration` enabled), **Cloud Run**, **Secret Manager**, **Serverless VPC Access**, and **Vertex AI** APIs enabled.
- `gcloud` CLI authenticated against your target project and Python 3.10+.

### Part 1: Configure AlloyDB & Vector Search

1. Grant the AlloyDB service account `roles/aiplatform.user` (Vertex AI User) and set up IAM + Secret Manager:
   ```bash
   export PROJECT_ID="your-gcp-project-id"
   export REGION="us-west1"
   export DB_PASSWORD="your-alloydb-password"

   chmod +x scripts/*.sh
   ./scripts/setup_iam_and_secrets.sh
   ```
2. Connect to the `postgres` database in **AlloyDB Studio** (or via `psql`) and run the SQL scripts in order:
   1. [`sql/01_enable_extensions.sql`](sql/01_enable_extensions.sql)
   2. [`sql/02_create_table.sql`](sql/02_create_table.sql)
   3. [`sql/03_seed_data.sql`](sql/03_seed_data.sql)
   4. [`sql/04_generate_embeddings.sql`](sql/04_generate_embeddings.sql)
   5. [`sql/05_vector_search_examples.sql`](sql/05_vector_search_examples.sql) *(optional verification)*
   6. [`sql/06_create_vector_index.sql`](sql/06_create_vector_index.sql)

### Part 2: Deploy MCP Toolbox to Cloud Run

Deploy the container (`us-central1-docker.pkg.dev/database-toolbox/toolbox/toolbox:latest`) with `tools.yaml` injected from Secret Manager and routed to AlloyDB over a Serverless VPC Access connector:

```bash
export PROJECT_ID="your-gcp-project-id"
export REGION="us-west1"

# Lab/demo mode (allows external Cloud Shell access):
./scripts/deploy_toolbox.sh

# Production mode (enforces --no-allow-unauthenticated and --ingress=internal):
# PRODUCTION_MODE=true ./scripts/deploy_toolbox.sh
```

Copy the printed `SECURE_API_URL` from the deployment output.

*(Optional local testing)* To test MCP Toolbox locally against an authorized network before deploying to Cloud Run:
```bash
./scripts/run_toolbox_local.sh
```

### Part 3: Run the Google ADK Agent

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt

cp agent/multi_tool_agent/.env.example agent/multi_tool_agent/.env
# Edit agent/multi_tool_agent/.env with your PROJECT_ID and SECURE_API_URL
```

Launch the interactive ADK CLI from the `agent/` directory:

```bash
cd agent
export SECURE_API_URL="https://your-toolbox-service-url.a.run.app"
adk run multi_tool_agent
```

> **Note:** Frontier Gemini models such as `gemini-3.8-flash` require the Vertex AI `global` endpoint (`GOOGLE_CLOUD_LOCATION=global`), even when AlloyDB and Cloud Run are deployed in a regional location such as `us-west1`.

---

## Sample Test Prompts

| Prompt | Tool Triggered | What It Tests |
| --- | --- | --- |
| *"Find articles or policies that discuss water damage from broken pipes."* | `find_similar_customer_records` | Real-time embedding generation + vector similarity search across policies and KB articles. |
| *"What are the details of the record with ID POL-11000139?"* | `get_record_by_id` | Deterministic exact-ID lookup (Workers Compensation Policy for `CUST-11155`). |
| *"Search for any articles related to fraud or suspicious claims."* | `find_similar_customer_records` | Dynamic semantic retrieval on an unrelated domain (`ART-11000140`). |

### Live Demo Output (`adk run multi_tool_agent`)

Verified output captured against AlloyDB (`text-embedding-005` + `pgvector`), MCP Toolbox on Cloud Run, and Google ADK (`gemini-3.8-flash`):

<details open>
<summary><strong>1. Semantic Vector Search — Water Damage from Broken Pipes</strong></summary>

> **User:** Find articles or policies that discuss water damage from broken pipes.
>
> **claims_assistant:**
> Here are the most relevant articles discussing water damage from broken pipes:
>
> 1. **Damage Identification from Frozen Pipes**
>    - **Record ID:** `ART-11000122`
>    - **Summary:** A guide detailing how to identify damage resulting from frozen and burst pipes, including signs of pipe bursts (such as visible cracks or slow leaks post-thaw), resulting water damage types, and prevention tips.
> 2. **Standard Procedure for Mitigating Water Damage**
>    - **Record ID:** `ART-10326507`
>    - **Summary:** Outlines standard residential water damage mitigation procedures, including shutting off the main water supply, identifying leak sources (such as burst pipes or appliance failures), water extraction, drying, and structural damage assessment.
>
> **Other Related Articles on Water Damage:**
> - **Coverage for Sewer Line Backups Explained** (`ART-11000118`) – Explains policy coverage, standard exclusions, and endorsements for water backup vs. flood damage.
> - **Differentiating Wind vs. Water Damage Internally** (`ART-11000114`) – Technical bulletin on identifying internal water damage (e.g., staining with tide lines) versus wind-driven rain damage.
> - **Mold Identification and Remediation Basics** (`ART-10329436`) – Guidance on inspecting and remediating mold growth following water damage incidents.

</details>

<details open>
<summary><strong>2. Deterministic Record Lookup — Policy ID <code>POL-11000139</code></strong></summary>

> **User:** What are the details of the record with ID POL-11000139?
>
> **claims_assistant:**
> Here are the details for record **POL-11000139**:
> - **Record ID:** `POL-11000139`
> - **Type:** Policy
> - **Title:** Workers Compensation Policy
> - **Status:** Active
> - **Customer / Policy Number:** `CUST-11155`
> - **Country:** US
> - **Effective Date:** March 14, 2023
> - **Number of Claims:** 0
> - **Associated File:** `policy_11155_wc.pdf`
> - **Abstract / Description:** Workers' Compensation policy for a small contracting business with 5 employees. Provides coverage for medical expenses and lost wages for employees injured on the job, as required by state law.

</details>

<details open>
<summary><strong>3. Cross-Domain Semantic Search — Fraud &amp; Suspicious Claims</strong></summary>

> **User:** Search for any articles related to fraud or suspicious claims.
>
> **claims_assistant:**
> Here are the articles related to fraud and suspicious claims:
>
> 1. **Red Flags for Property Claim Fraud**
>    - **Record ID:** `ART-11000140`
>    - **Summary:** An overview of common indicators of potential insurance fraud in property claims. Red flags include claims filed shortly after policy inception, handwritten receipts for expensive items, refusal to allow an on-site scene inspection, and inconsistencies or discrepancies in the claimant's statement.
> 2. **Substantiating a Personal Property Theft Claim**
>    - **Record ID:** `ART-11000112`
>    - **Summary:** Provides guidance on validating and verifying claims for stolen personal property, detailing acceptable forms of proof of ownership and valuation (receipts, photos, appraisals, credit card statements) and the role of police reports in detecting unverifiable or inflated claims.

</details>

---

## Production Security Hardening Notes

- **Private Ingress & IAM Auth:** In production, deploy Cloud Run with `PRODUCTION_MODE=true` (`--no-allow-unauthenticated` and `--ingress=internal`), grant the agent's runtime service account `roles/run.invoker`, and pass a Google-signed OIDC ID token via `ToolboxSyncClient(..., client_headers=...)`.
- **Zero Static Secrets in Git:** Database credentials and rendered `tools.yaml` live exclusively in Secret Manager; `.gitignore` blocks `.env`, `.venv/`, and local binaries.
- **Vector Index Tuning:** The lab uses `ivfflat (abstract_embeddings vector_l2_ops)`. For large-scale production workloads querying cosine distance (`<=>`), switch to `vector_cosine_ops` or AlloyDB's **ScaNN** index (`USING scann`) for lower latency and higher recall.
