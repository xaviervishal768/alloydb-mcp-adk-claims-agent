-- Task 3: Verify in-database Vertex AI embedding generation and populate abstract_embeddings.

-- 1. Sanity check embedding generation (returns a 768-dimensional float array)
SELECT embedding('text-embedding-005', 'AlloyDB is a managed, cloud-hosted SQL database service.');

-- 2. Generate and store embeddings for all customer policy and article abstracts
UPDATE customer_records_data
SET abstract_embeddings = embedding('text-embedding-005', abstract);
